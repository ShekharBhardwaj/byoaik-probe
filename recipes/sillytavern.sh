#!/usr/bin/env bash
# SillyTavern, run from its Docker image and driven through the HTTP calls its
# web page makes: save an OpenAI key in its secrets, check the connection,
# send one chat message.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
# Its allow-list only admits the machine it runs on, and inside Docker the
# caller is the Docker gateway, so the allow-list is switched off for the test.
set -u
docker run -d --name sillytavern --network "$PROBE_NET" -p 127.0.0.1:8000:8000 \
  -e SILLYTAVERN_LISTEN=true -e SILLYTAVERN_WHITELISTMODE=false -e SILLYTAVERN_SECURITYOVERRIDE=true \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  ghcr.io/sillytavern/sillytavern:latest > /dev/null
B=http://127.0.0.1:8000; C="$HOME/work/st-cookies.txt"; J='Content-Type: application/json'
for _ in $(seq 1 90); do curl -sf -o /dev/null -m 5 -c "$C" "$B/csrf-token" && break; sleep 2; done
TOKEN="$(curl -sS -m 5 -b "$C" -c "$C" "$B/csrf-token" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("token",""))')"
[ -n "$TOKEN" ] || { echo "server did not start or refused the connection"; curl -sS -m 5 -i "$B/csrf-token" | head -20; docker logs --tail 40 sillytavern 2>&1 | cut -c1-220; exit 1; }
X="X-CSRF-Token: $TOKEN"
BODY="$(python3 -c 'import json,os; print(json.dumps({"key":"api_key_openai","value":os.environ["OPENAI_API_KEY"]}))')"
curl -sS -o /dev/null -w "save key: %{http_code}\n" -b "$C" "$B/api/secrets/write" -H "$J" -H "$X" -d "$BODY"
curl -sS -m 60 -w "\ncheck connection: %{http_code}\n" -b "$C" "$B/api/backends/chat-completions/status" -H "$J" -H "$X" -d '{"chat_completion_source":"openai"}' | tail -c 300
curl -sS -m 60 -w "\nchat: %{http_code}\n" -b "$C" "$B/api/backends/chat-completions/generate" -H "$J" -H "$X" \
  -d '{"chat_completion_source":"openai","model":"gpt-4o-mini","stream":false,"max_tokens":20,"messages":[{"role":"user","content":"Say hi"}]}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 6
docker logs --tail 25 sillytavern 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
