#!/usr/bin/env bash
# Bifrost, run from its Docker image as its README describes. The key is in the
# gateway's environment; its config.json names OpenAI as a provider, pointing at
# that variable, and one chat request is sent through the gateway.
# A new gateway refuses requests until an admin account and a virtual key exist.
# For the test that requirement is turned off, with the gateway's own
# enforce_auth_on_inference setting. That is not how to run it for real.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
D="$HOME/bifrost-data"; mkdir -p "$D"; chmod 777 "$D"
cat > "$D/config.json" <<'JSON'
{
  "$schema": "https://www.getbifrost.ai/schema",
  "client": { "enforce_auth_on_inference": false },
  "providers": { "openai": { "keys": [ { "name": "openai-key-1", "value": "env.OPENAI_API_KEY", "models": ["*"], "weight": 1.0 } ] } }
}
JSON
docker run -d --name bifrost -v "$D:/app/data" --network "$PROBE_NET" -p 127.0.0.1:8088:8080 \
  -e OPENAI_API_KEY="$OPENAI_API_KEY" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt \
  maximhq/bifrost > /dev/null
B=http://127.0.0.1:8088
for _ in $(seq 1 60); do curl -sf -o /dev/null -m 5 "$B/health" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/health" || { docker logs --tail 40 bifrost; exit 1; }
curl -sS -m 60 -w "\nchat: %{http_code}\n" "$B/v1/chat/completions" -H 'Content-Type: application/json' \
  -d '{"model":"openai/gpt-4o-mini","messages":[{"role":"user","content":"Say hi"}]}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 8
docker logs --tail 25 bifrost 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
