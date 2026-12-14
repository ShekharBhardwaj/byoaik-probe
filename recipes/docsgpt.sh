#!/usr/bin/env bash
# DocsGPT, run from its published Docker images (arc53/docsgpt, the image that
# serves both the API and the web page on port 7091), with the Postgres image
# the project ships and Redis next to it. The Celery worker is left out: it
# only handles document ingest and query embedding, and no document is indexed.
# The key is given the documented way, in the server's environment:
# LLM_PROVIDER=openai, LLM_NAME and API_KEY (the same lines the project's .env
# file holds). Then one question is sent to the app's own /api/answer route
# with isNoneDoc set, so no document search runs and the question goes
# straight to the model.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name docsgpt-redis --network "$PROBE_NET" redis:6-alpine > /dev/null
docker run -d --name docsgpt-postgres --network "$PROBE_NET" \
  -e POSTGRES_USER=docsgpt -e POSTGRES_PASSWORD=docsgpt -e POSTGRES_DB=docsgpt \
  arc53/docsgpt-postgres:16-0.8.7 > /dev/null
# The backend sets up its database tables when it starts and stops if the
# database is not there yet, so wait for Postgres first.
for _ in $(seq 1 60); do docker exec docsgpt-postgres pg_isready -U docsgpt -d docsgpt > /dev/null 2>&1 && break; sleep 2; done
sleep 3
# Run as root, as the project's own compose files do.
docker run -d --name docsgpt --user root --network "$PROBE_NET" -p 127.0.0.1:7091:7091 \
  -e LLM_PROVIDER=openai -e LLM_NAME=gpt-5.4-mini -e API_KEY="$OPENAI_API_KEY" \
  -e INTERNAL_KEY=probe-internal-key \
  -e CELERY_BROKER_URL=redis://docsgpt-redis:6379/0 \
  -e CELERY_RESULT_BACKEND=redis://docsgpt-redis:6379/1 \
  -e CACHE_REDIS_URL=redis://docsgpt-redis:6379/2 \
  -e POSTGRES_URI=postgresql://docsgpt:docsgpt@docsgpt-postgres:5432/docsgpt \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  arc53/docsgpt:latest > /dev/null
B=http://127.0.0.1:7091
# First start runs the database migrations, which can take a while.
for _ in $(seq 1 180); do curl -sf -o /dev/null "$B/api/health" && break; sleep 2; done
curl -sS -o /dev/null -w "health: %{http_code}\n" "$B/api/health" || echo "server did not answer the health check"
# No sign-in is configured (AUTH_TYPE unset), so every caller is the local user.
# A wrong key makes the provider refuse, and the app then answers 400 here.
curl -sS -m 120 -w "\nanswer: %{http_code}\n" "$B/api/answer" -H 'Content-Type: application/json' \
  -d '{"question":"Say hi","isNoneDoc":true}' | sed "s/$OPENAI_API_KEY/<test key>/g" | tail -c 500
echo
sleep 8
docker logs --tail 25 docsgpt 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
