#!/usr/bin/env bash
# Letta, run from its Docker image with the key in the server's environment,
# as its instructions describe, and driven through its REST API: create an
# agent on an OpenAI model, send it one message.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name letta --network "$PROBE_NET" -p 127.0.0.1:8283:8283 \
  -e OPENAI_API_KEY="$OPENAI_API_KEY" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  letta/letta:latest > /dev/null
B=http://127.0.0.1:8283; J='Content-Type: application/json'
for _ in $(seq 1 120); do curl -sf -o /dev/null -m 5 "$B/v1/health/" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/v1/health/" || { docker logs --tail 40 letta 2>&1 | cut -c1-220; exit 1; }
curl -sS -m 60 "$B/v1/models/" | head -c 300; echo
AGENT="$(curl -sS -m 90 "$B/v1/agents/" -H "$J" -d '{"name":"probe","model":"openai/gpt-4o-mini","embedding":"openai/text-embedding-3-small","memory_blocks":[{"label":"persona","value":"A test agent."}]}')"
echo "$AGENT" | head -c 300 | sed "s/$OPENAI_API_KEY/<test key>/g"; echo
ID="$(echo "$AGENT" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("id",""))' 2>/dev/null)"
echo "agent: ${ID:-none}"
[ -n "$ID" ] && curl -sS -m 90 -w "\nmessage: %{http_code}\n" "$B/v1/agents/$ID/messages" -H "$J" -d '{"messages":[{"role":"user","content":"Say hi"}]}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 8
docker logs --tail 30 letta 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
