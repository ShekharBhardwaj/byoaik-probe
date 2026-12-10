#!/usr/bin/env bash
# LibreChat, run from its Docker image with the MongoDB it needs, and driven
# through the HTTP calls its web page makes: register and sign in, save an
# OpenAI key under the account (the server is set to "user_provided", so it
# has no key of its own), list models, send one chat message.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
UA='Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/142.0.0.0 Safari/537.36'
docker run -d --name mongodb --network "$PROBE_NET" mongo:8.0 mongod --noauth > /dev/null
docker run -d --name librechat --network "$PROBE_NET" -p 127.0.0.1:3080:3080 \
  -e HOST=0.0.0.0 -e PORT=3080 -e MONGO_URI=mongodb://mongodb:27017/LibreChat \
  -e OPENAI_API_KEY=user_provided -e ENDPOINTS=openAI -e SEARCH=false \
  -e ALLOW_REGISTRATION=true -e ALLOW_EMAIL_LOGIN=true -e ALLOW_UNVERIFIED_EMAIL_LOGIN=true \
  -e CREDS_KEY="$(openssl rand -hex 32)" -e CREDS_IV="$(openssl rand -hex 16)" \
  -e JWT_SECRET=probe-jwt-secret-0123456789abcdef -e JWT_REFRESH_SECRET=probe-refresh-secret-0123456789abcdef \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt \
  ghcr.io/danny-avila/librechat:latest > /dev/null
B=http://127.0.0.1:3080
for _ in $(seq 1 90); do curl -sf -o /dev/null -A "$UA" "$B/api/config" && break; sleep 2; done
curl -sf -o /dev/null -A "$UA" "$B/api/config" || { echo "server did not start"; docker logs --tail 40 librechat; exit 1; }
J='Content-Type: application/json'
curl -sS -o /dev/null -w "register: %{http_code}\n" -A "$UA" "$B/api/auth/register" -H "$J" \
  -d '{"name":"Probe","username":"probe","email":"probe@example.com","password":"probe-Password-1","confirm_password":"probe-Password-1"}'
TOKEN="$(curl -sS -A "$UA" "$B/api/auth/login" -H "$J" -d '{"email":"probe@example.com","password":"probe-Password-1"}' \
  | python3 -c 'import json,sys; print(json.load(sys.stdin).get("token",""))')"
[ -n "$TOKEN" ] || { echo "sign-in failed"; docker logs --tail 40 librechat; exit 1; }
echo "signed in"
A="Authorization: Bearer $TOKEN"
EXP="$(date -u -d '+1 day' +%Y-%m-%dT%H:%M:%S.000Z)"
BODY="$(python3 -c 'import json,os,sys; print(json.dumps({"name":"openAI","value":json.dumps({"apiKey":os.environ["OPENAI_API_KEY"]}),"expiresAt":sys.argv[1]}))' "$EXP")"
curl -sS -o /dev/null -w "save key: %{http_code}\n" -A "$UA" -X PUT "$B/api/keys" -H "$A" -H "$J" -d "$BODY"
curl -sS -o /dev/null -w "list models: %{http_code}\n" -m 60 -A "$UA" "$B/api/models" -H "$A"
# The web page sends the saved key's expiry date with each message; the server only loads the key when it is there.
curl -sS -m 60 -A "$UA" "$B/api/agents/chat/openAI" -H "$A" -H "$J" \
  -d "{\"text\":\"Say hi\",\"endpoint\":\"openAI\",\"endpointType\":\"openAI\",\"model\":\"gpt-4o-mini\",\"key\":\"$EXP\",\"conversationId\":null,\"parentMessageId\":\"00000000-0000-0000-0000-000000000000\",\"isContinued\":false,\"isEdited\":false,\"overrideParentMessageId\":null,\"responseMessageId\":null}" | head -c 400
echo
sleep 12
docker logs --tail 25 librechat 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
