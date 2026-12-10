#!/usr/bin/env bash
# NextChat, run from its Docker image with no key on the server, the way a
# person who brings their own key uses it: the web page keeps the key in the
# browser and sends it with each message to the app's own server, which passes
# the message on. This sends that same request.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name nextchat --network "$PROBE_NET" -p 127.0.0.1:3000:3000 \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  yidadaa/chatgpt-next-web > /dev/null
B=http://127.0.0.1:3000
for _ in $(seq 1 60); do curl -sf -o /dev/null -m 5 "$B/api/config" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/api/config" || { docker logs --tail 40 nextchat; exit 1; }
curl -sS -m 60 -w "\nchat: %{http_code}\n" "$B/api/openai/v1/chat/completions" -H 'Content-Type: application/json' \
  -H "Authorization: Bearer $OPENAI_API_KEY" \
  -d '{"model":"gpt-4o-mini","stream":false,"messages":[{"role":"user","content":"Say hi"}]}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 6
docker logs --tail 20 nextchat 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
