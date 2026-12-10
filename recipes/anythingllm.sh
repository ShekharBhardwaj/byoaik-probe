#!/usr/bin/env bash
# AnythingLLM, run from its Docker image as its own instructions describe, and
# driven through the HTTP calls its web page makes: choose OpenAI as the
# provider and save the key, create a workspace, send one chat message.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
# When the probe is testing the off switch, DISABLE_TELEMETRY is set and is
# handed to the container, as the project's README describes.
set -u
S="$HOME/anythingllm"; mkdir -p "$S"; touch "$S/.env"; chmod -R 777 "$S"
docker run -d --name anythingllm --network "$PROBE_NET" -p 127.0.0.1:3001:3001 \
  -v "$S:/app/server/storage" -v "$S/.env:/app/server/.env" -e STORAGE_DIR=/app/server/storage \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt \
  ${DISABLE_TELEMETRY:+-e DISABLE_TELEMETRY="$DISABLE_TELEMETRY"} \
  mintplexlabs/anythingllm > /dev/null
B=http://127.0.0.1:3001/api
for _ in $(seq 1 90); do curl -sf -o /dev/null "$B/ping" && break; sleep 2; done
curl -sf "$B/ping" || { echo "server did not start"; docker logs --tail 30 anythingllm; exit 1; }
echo
curl -sS -o /dev/null -w "save provider and key: %{http_code}\n" "$B/system/update-env" -H 'Content-Type: application/json' \
  -d "{\"LLMProvider\":\"openai\",\"OpenAiKey\":\"$OPENAI_API_KEY\",\"OpenAiModelPref\":\"gpt-4o-mini\"}"
SLUG="$(curl -sS "$B/workspace/new" -H 'Content-Type: application/json' -d '{"name":"probe"}' | python3 -c 'import json,sys; print((json.load(sys.stdin).get("workspace") or {}).get("slug",""))')"
echo "workspace: ${SLUG:-none}"
# A new workspace is in "automatic" mode, which hands the message to an agent
# over a websocket the web page would open. Plain chat mode sends it directly.
curl -sS -o /dev/null -w "set chat mode: %{http_code}\n" "$B/workspace/$SLUG/update" -H 'Content-Type: application/json' -d '{"chatMode":"chat"}'
curl -sS -m 60 "$B/workspace/$SLUG/stream-chat" -H 'Content-Type: application/json' -d '{"message":"Say hi","mode":"chat"}' | head -c 400
echo
sleep 8
docker logs --tail 15 anythingllm 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
