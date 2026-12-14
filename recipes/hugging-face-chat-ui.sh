#!/usr/bin/env bash
# Chat UI, run from its Docker image as its README describes, with the OpenAI
# base URL and the key in the server's environment. The server lists the
# provider's models when it starts; then one conversation is started and one
# message sent through the calls its web page makes.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name chatui --network "$PROBE_NET" -p 127.0.0.1:3000:3000 \
  -e OPENAI_BASE_URL=https://api.openai.com/v1 -e OPENAI_API_KEY="$OPENAI_API_KEY" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e NODE_EXTRA_CA_CERTS=/probe-ca.crt \
  ghcr.io/huggingface/chat-ui-db:latest > /dev/null
B=http://127.0.0.1:3000
for _ in $(seq 1 90); do [ "$(curl -s -o /dev/null -w '%{http_code}' -m 5 "$B/")" = 200 ] && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 10 "$B/" || { docker logs --tail 40 chatui; exit 1; }
J="$HOME/chatui.cookies"
curl -sS -m 30 -c "$J" -b "$J" -o /dev/null -w "models: %{http_code}\n" "$B/api/models"
CONV="$(curl -sS -m 30 -c "$J" -b "$J" "$B/conversation" -H 'Content-Type: application/json' -H "Origin: $B" -d '{"model":"gpt-4o-mini"}' \
  | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("conversationId",""))
except Exception: print("")')"
echo "conversation: ${CONV:-none}"
if [ -n "$CONV" ]; then
  curl -sS -m 60 -c "$J" -b "$J" -w "\nmessage: %{http_code}\n" "$B/conversation/$CONV" -H "Origin: $B" \
    -F 'data={"inputs":"Say hi","id":"11111111-1111-4111-8111-111111111111","is_retry":false,"is_continue":false}' | tail -c 300
fi
sleep 8
docker logs --tail 20 chatui 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
