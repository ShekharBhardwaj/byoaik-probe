#!/usr/bin/env bash
# Bifrost, run from its Docker image as its README describes. The key is in the
# gateway's environment; OpenAI is added as a provider through the gateway's own
# API, pointing at that variable, and one chat request is sent through it.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name bifrost --network "$PROBE_NET" -p 127.0.0.1:8088:8080 \
  -e OPENAI_API_KEY="$OPENAI_API_KEY" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt \
  maximhq/bifrost > /dev/null
B=http://127.0.0.1:8088
for _ in $(seq 1 60); do curl -sf -o /dev/null -m 5 "$B/health" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/health" || { docker logs --tail 40 bifrost; exit 1; }
curl -sS -m 20 -w "\nadd provider: %{http_code}\n" "$B/api/providers" -H 'Content-Type: application/json' \
  -d '{"provider":"openai","keys":[{"name":"openai-key-1","value":"env.OPENAI_API_KEY","models":["*"],"weight":1.0}]}' | tail -c 300 | sed "s/$OPENAI_API_KEY/<test key>/g"
curl -sS -m 60 -w "\nchat: %{http_code}\n" "$B/v1/chat/completions" -H 'Content-Type: application/json' \
  -d '{"model":"openai/gpt-4o-mini","messages":[{"role":"user","content":"Say hi"}]}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 8
docker logs --tail 25 bifrost 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
