#!/usr/bin/env bash
# Khoj, run from its Docker image with the pgvector Postgres its compose file
# uses, in the mode that file starts (--anonymous-mode --non-interactive). The
# key is given the documented way, OPENAI_API_KEY in the server's environment.
# Then one question is sent to the app's own /api/chat route, starting with
# /general, which is Khoj's command for answering without searching notes.
# The search, code and computer containers of the compose file are left out.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name khoj-db --network "$PROBE_NET" \
  -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=postgres -e POSTGRES_DB=postgres pgvector/pgvector:pg15 > /dev/null
for _ in $(seq 1 60); do docker exec khoj-db pg_isready -U postgres > /dev/null 2>&1 && break; sleep 2; done
sleep 3
docker run -d --name khoj --network "$PROBE_NET" -p 127.0.0.1:42110:42110 -w /app \
  -e POSTGRES_DB=postgres -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=postgres -e POSTGRES_HOST=khoj-db -e POSTGRES_PORT=5432 \
  -e KHOJ_DJANGO_SECRET_KEY=probe-secret -e KHOJ_DEBUG=False \
  -e KHOJ_ADMIN_EMAIL=probe@example.com -e KHOJ_ADMIN_PASSWORD=probe-Password-1 \
  -e OPENAI_API_KEY="$OPENAI_API_KEY" ${KHOJ_TELEMETRY_DISABLE:+-e KHOJ_TELEMETRY_DISABLE="$KHOJ_TELEMETRY_DISABLE"} \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt -e CURL_CA_BUNDLE=/probe-ca.crt \
  ghcr.io/khoj-ai/khoj:latest --host=0.0.0.0 --port=42110 -vv --anonymous-mode --non-interactive > /dev/null
B=http://localhost:42110
# The first start sets up the database and fetches the search models.
for _ in $(seq 1 240); do curl -sf -o /dev/null -m 5 "$B/api/health" && break; sleep 2; done
curl -sS -o /dev/null -w "health: %{http_code}\n" -m 10 "$B/api/health" || { docker logs --tail 60 khoj 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"; exit 1; }
curl -sS -m 120 -w "\nchat: %{http_code}\n" "$B/api/chat?client=web" -H 'Content-Type: application/json' \
  -d '{"q":"/general Say hi","stream":false}' | sed "s/$OPENAI_API_KEY/<test key>/g" | tail -c 500
# Two ordinary actions that need no AI provider, so a made-up key does not stop
# them: adding a note and searching the notes.
echo "Buy milk and water the plants." > "$HOME/note.md"
curl -sS -m 120 -o /dev/null -w "add note: %{http_code}\n" -X PATCH "$B/api/content?client=web" -F "files=@$HOME/note.md;type=text/markdown"
curl -sS -m 120 -o /dev/null -w "search: %{http_code}\n" "$B/api/search?q=plants&client=web"
# Khoj's source uploads usage data on a two-minute timer, so stay long enough
# to see whether it does.
sleep 200
docker logs khoj 2>&1 | grep -i telemetry | cut -c1-220 | tail -n 12
docker logs --tail 25 khoj 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
