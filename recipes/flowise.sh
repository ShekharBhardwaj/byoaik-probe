#!/usr/bin/env bash
# Flowise, run from its Docker image as its README describes, and driven
# through the HTTP calls its web page makes: create the first account on the
# setup page, sign in, save the key as an "OpenAI API" credential, save the
# app's own "Conversation Chain" template as a chatflow that uses that
# credential with gpt-4o-mini, then send one message to its prediction address.
# The key is given the way a user would give it: on the Credentials page.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name flowise --network "$PROBE_NET" -p 127.0.0.1:3000:3000 \
  -e PORT=3000 -e SECURE_COOKIES=false \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt \
  flowiseai/flowise:latest > /dev/null
B=http://127.0.0.1:3000/api/v1
for _ in $(seq 1 90); do curl -sf -o /dev/null -m 5 "$B/ping" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/ping" || { docker logs --tail 40 flowise; exit 1; }
# The web page marks its calls with x-request-from: internal, which makes the
# server check the sign-in cookies instead of asking for a Flowise API key.
# x-forwarded-proto is sent so the sign-in cookies are issued over plain http
# even if the server decides they must be "secure".
H=(-H 'Content-Type: application/json' -H 'x-request-from: internal' -H 'x-forwarded-proto: https')
EMAIL=probe@example.com; PW='probe-Password-1!'
curl -sS -o /dev/null -w "create first account: %{http_code}\n" -m 60 "$B/account/register" "${H[@]}" \
  -d "{\"user\":{\"name\":\"Probe\",\"email\":\"$EMAIL\",\"credential\":\"$PW\"}}"
HDR="$HOME/flowise.headers"
curl -sS -o /dev/null -D "$HDR" -w "sign in: %{http_code}\n" -m 60 "$B/auth/login" "${H[@]}" \
  -d "{\"email\":\"$EMAIL\",\"password\":\"$PW\"}"
# Collect every cookie the sign-in set (token, refreshToken and the session).
COOKIE="$(grep -i '^set-cookie:' "$HDR" | sed -e 's/^[^:]*: *//' -e 's/;.*//' | tr -d '\r' | paste -sd ';' - | sed 's/;/; /g')"
echo "cookies: $(printf '%s' "$COOKIE" | tr ';' '\n' | sed -e 's/^ *//' -e 's/=.*//' | paste -sd ',' -)"
A=("${H[@]}" -H "Cookie: $COOKIE")
CRED="$(curl -sS -m 30 "$B/credentials" "${A[@]}" \
  -d "{\"name\":\"probe-openai\",\"credentialName\":\"openAIApi\",\"plainDataObj\":{\"openAIApiKey\":\"$OPENAI_API_KEY\"}}" \
  | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("id",""))
except Exception: print("")')"
echo "credential: ${CRED:-none}"
# Take the Conversation Chain template that ships inside this version of the
# app, point its ChatOpenAI node at the saved credential, and save it.
BODY="$HOME/flowise.chatflow.json"
curl -sS -m 60 "$B/marketplaces/templates" "${A[@]}" | CRED="$CRED" python3 -c 'import json,os,sys
try:
    items=json.load(sys.stdin)
    t=[x for x in items if x.get("templateName")=="Conversation Chain" and x.get("type")=="Chatflow"][0]
    f=json.loads(t["flowData"])
    for n in f["nodes"]:
        d=n["data"]
        if d.get("name")=="chatOpenAI":
            d["credential"]=os.environ["CRED"]
            d["inputs"]["FLOWISE_CREDENTIAL_ID"]=os.environ["CRED"]
            d["inputs"]["modelName"]="gpt-4o-mini"
    flow={"nodes":f["nodes"],"edges":f["edges"],"viewport":{"x":0,"y":0,"zoom":1}}
    print(json.dumps({"name":"probe","type":"CHATFLOW","deployed":False,"isPublic":False,"flowData":json.dumps(flow)}))
    print("template nodes:", ",".join(n["data"]["name"] for n in f["nodes"]), file=sys.stderr)
except Exception as e:
    print("{}"); print("template not found:", e, file=sys.stderr)' > "$BODY"
FLOW="$(curl -sS -m 30 "$B/chatflows" "${A[@]}" --data-binary "@$BODY" \
  | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("id",""))
except Exception: print("")')"
echo "chatflow: ${FLOW:-none}"
# The prediction address is the public one an embedded chat or a script uses.
curl -sS -m 90 "$B/prediction/$FLOW" -H 'Content-Type: application/json' -d '{"question":"Say hi","streaming":false}' \
  | head -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
echo
sleep 8
docker logs --tail 20 flowise 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
