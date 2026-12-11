#!/usr/bin/env bash
# Karakeep, run from its Docker image with the key in the server's environment,
# as its documentation describes for automatic tagging. Through the app's own
# API: create an account, get an API key for it, save one text note. Saving it
# is what makes the app ask the model for tags.
# The search service is started as in the project's compose file. Its browser
# container is left out: a text note is not crawled, and a browser makes
# connections of its own that are not Karakeep's.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
MEILI="$(openssl rand -hex 24)"
docker run -d --name meilisearch --network "$PROBE_NET" -e MEILI_NO_ANALYTICS=true -e MEILI_MASTER_KEY="$MEILI" getmeili/meilisearch:v1.55.0 > /dev/null
docker run -d --name karakeep --network "$PROBE_NET" -p 127.0.0.1:3000:3000 \
  -e NEXTAUTH_SECRET="$(openssl rand -hex 32)" -e NEXTAUTH_URL=http://127.0.0.1:3000 -e MEILI_ADDR=http://meilisearch:7700 -e MEILI_MASTER_KEY="$MEILI" \
  -v karakeep-data:/data -e DATA_DIR=/data -e OPENAI_API_KEY="$OPENAI_API_KEY" -e INFERENCE_TEXT_MODEL=gpt-4o-mini \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt \
  ghcr.io/karakeep-app/karakeep:release > /dev/null
B=http://127.0.0.1:3000
for _ in $(seq 1 90); do curl -sf -o /dev/null -m 5 "$B/api/health" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/api/health" || { docker logs --tail 40 karakeep; exit 1; }
PW="$(openssl rand -hex 12)"
curl -sS -m 20 -o /dev/null -w "create account: %{http_code}\n" "$B/api/trpc/users.create" -H 'Content-Type: application/json' -H "Origin: $B" \
  -d "{\"json\":{\"name\":\"probe\",\"email\":\"probe@example.com\",\"password\":\"$PW\",\"confirmPassword\":\"$PW\"}}"
TOKEN="$(curl -sS -m 20 "$B/api/trpc/apiKeys.exchange" -H 'Content-Type: application/json' -H "Origin: $B" \
  -d "{\"json\":{\"keyName\":\"probe\",\"email\":\"probe@example.com\",\"password\":\"$PW\"}}" | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["data"]["json"]["key"])' 2>/dev/null)"
echo "api key: $([ -n "$TOKEN" ] && echo ok || echo none)"
curl -sS -m 20 -o /dev/null -w "save note: %{http_code}\n" "$B/api/v1/bookmarks" -H 'Content-Type: application/json' -H "Authorization: Bearer $TOKEN" \
  -d '{"type":"text","text":"Green tea is made from unoxidised leaves and is popular in Japan and China."}'
sleep 45
docker logs --tail 30 karakeep 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
