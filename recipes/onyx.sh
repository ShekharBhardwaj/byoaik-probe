#!/usr/bin/env bash
# Onyx (formerly Danswer), run from its published backend image
# (onyxdotapp/onyx-backend) in the project's own "Onyx Lite" layout
# (deployment/docker_compose/docker-compose.onyx-lite.yml): only the API server
# and Postgres. The vector database, Redis, the object store, the background
# worker and both model servers are left out, exactly as that overlay does, by
# setting DISABLE_VECTOR_DB=true and the three *_BACKEND=postgres switches.
# The web page and nginx are left out too; the API server is driven directly
# with the same HTTP calls the admin page makes: register the first user (who
# becomes the admin), sign in, then use the "test LLM provider" call of the
# admin LLM page with OpenAI and the key. That call makes the server send one
# small chat request to the provider.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name onyx-db --network "$PROBE_NET" --shm-size 1g \
  -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=password \
  postgres:15.2-alpine -c max_connections=250 > /dev/null
for _ in $(seq 1 60); do docker exec onyx-db pg_isready -U postgres > /dev/null 2>&1 && break; sleep 2; done
sleep 3
# The same start command as the api_server service in docker-compose.yml:
# run the database migrations, then start the server on port 8080 (published
# on host port 8090, because the probe itself uses 8080).
# USER_AUTH_SECRET must be set or the server refuses to start.
docker run -d --name onyx-api --network "$PROBE_NET" -p 127.0.0.1:8090:8080 \
  -e AUTH_TYPE=basic \
  -e POSTGRES_HOST=onyx-db -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=password \
  -e DISABLE_VECTOR_DB=true -e FILE_STORE_BACKEND=postgres \
  -e CACHE_BACKEND=postgres -e AUTH_BACKEND=postgres \
  -e USER_AUTH_SECRET=probe0123456789abcdef0123456789abcdef0123456789abcdef0123456789ab \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  onyxdotapp/onyx-backend:latest \
  /bin/sh -c 'alembic upgrade head && echo "Starting Onyx Api Server" && uvicorn onyx.main:app --host 0.0.0.0 --port 8080' > /dev/null
B=http://127.0.0.1:8090
# First start runs a long chain of database migrations before the server
# listens, so allow up to 8 minutes.
for _ in $(seq 1 240); do curl -sf -o /dev/null -m 5 "$B/health" && break; sleep 2; done
curl -sS -o /dev/null -w "health: %{http_code}\n" -m 5 "$B/health" || echo "server did not answer the health check"
J="$HOME/onyx.cookies"; H='Content-Type: application/json'
# The first registered user is made the admin.
curl -sS -o /dev/null -w "register: %{http_code}\n" -m 60 "$B/auth/register" -H "$H" \
  -d '{"email":"probeadmin@example.com","username":"probeadmin@example.com","password":"probe-Password-1"}'
# Sign-in is a form post and sets the session cookie.
curl -sS -o /dev/null -w "login: %{http_code}\n" -m 60 -c "$J" "$B/auth/login" \
  --data-urlencode 'username=probeadmin@example.com' --data-urlencode 'password=probe-Password-1'
# The admin page's "test" call for a provider that is not saved yet. A wrong
# key makes the provider refuse, and the server then answers with an error
# status here; that is expected.
curl -sS -m 180 -b "$J" -w "\ntest: %{http_code}\n" "$B/admin/llm/test" -H "$H" \
  -d "{\"provider\":\"openai\",\"model\":\"gpt-4o-mini\",\"api_key\":\"$OPENAI_API_KEY\",\"api_key_changed\":true,\"custom_config_changed\":false}" \
  | sed "s/$OPENAI_API_KEY/<test key>/g" | tail -c 500
echo
sleep 8
docker logs --tail 30 onyx-api 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-260
exit 0
