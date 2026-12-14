#!/usr/bin/env bash
# Khoj, run from its Docker image with Postgres, as its docker-compose file
# describes, with the OpenAI key in the server's environment. Its optional
# search, sandbox and computer-use containers are left out. One chat message is
# sent through the API its web page uses.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name khoj-db --network "$PROBE_NET" -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=postgres -e POSTGRES_DB=postgres \
  pgvector/pgvector:pg15 > /dev/null
for _ in $(seq 1 30); do docker exec khoj-db pg_isready -U postgres > /dev/null 2>&1 && break; sleep 2; done
docker run -d --name khoj --network "$PROBE_NET" -p 127.0.0.1:42110:42110 \
  -e POSTGRES_DB=postgres -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=postgres -e POSTGRES_HOST=khoj-db -e POSTGRES_PORT=5432 \
  -e KHOJ_DJANGO_SECRET_KEY=probe-secret -e KHOJ_DEBUG=False -e KHOJ_ADMIN_EMAIL=probe@example.com -e KHOJ_ADMIN_PASSWORD=probe-Password-1 \
  -e OPENAI_API_KEY="$OPENAI_API_KEY" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt -e CURL_CA_BUNDLE=/probe-ca.crt \
  ghcr.io/khoj-ai/khoj:latest --host=0.0.0.0 --port=42110 -vv --anonymous-mode --non-interactive > /dev/null
B=http://127.0.0.1:42110
for _ in $(seq 1 150); do curl -sf -o /dev/null -m 5 "$B/api/health" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/api/health" || { docker logs --tail 40 khoj 2>&1 | cut -c1-220; exit 1; }
curl -sS -m 90 -w "\nchat: %{http_code}\n" "$B/api/chat" -H 'Content-Type: application/json' -d '{"q":"Say hi","stream":false}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 8
docker logs --tail 25 khoj 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
