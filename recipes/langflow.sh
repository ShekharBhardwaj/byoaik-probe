#!/usr/bin/env bash
# Langflow, run from its Docker image with auto-login turned on (the image
# ships with it off) and driven through the HTTP calls its web page makes:
# sign in automatically, make an API key for the run endpoint, copy the bundled
# "Basic Prompting" starter flow into a new flow with OpenAI gpt-4o-mini picked
# in its Language Model component, and run that flow once.
# The key is given the documented way: OPENAI_API_KEY in the server's
# environment. Langflow copies that into its "global variables" at startup and
# the Language Model component, whose own API key field is left blank, reads it
# from there.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name langflow --network "$PROBE_NET" -p 127.0.0.1:7860:7860 \
  -e LANGFLOW_AUTO_LOGIN=true -e OPENAI_API_KEY="$OPENAI_API_KEY" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  langflowai/langflow:latest > /dev/null
B=http://127.0.0.1:7860
JAR="$(mktemp)"; BODY="$(mktemp)"
for _ in $(seq 1 120); do curl -sf -o /dev/null -m 5 "$B/health_check" && break; sleep 2; done
curl -sf -o /dev/null -m 5 "$B/health_check" || { echo "server did not start"; docker logs --tail 30 langflow 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"; exit 1; }
echo "server is up"
# Auto-login answers with session cookies only, so keep them in a cookie jar.
curl -sS -o /dev/null -w "auto login: %{http_code}\n" -c "$JAR" "$B/api/v1/auto_login"
# The run endpoint only accepts a Langflow API key, so make one.
LF_KEY="$(curl -sS -b "$JAR" "$B/api/v1/api_key/" -H 'Content-Type: application/json' -d '{"name":"probe"}' \
  | python3 -c 'import json,sys; print(json.load(sys.stdin).get("api_key",""))')"
[ -n "$LF_KEY" ] || { echo "could not create a Langflow API key"; docker logs --tail 30 langflow 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"; exit 1; }
echo "made a Langflow API key"
# Take the bundled starter flow and choose the model, as picking it in the
# component's dropdown would.
curl -sS -m 60 "$B/api/v1/flows/basic_examples/" -H "x-api-key: $LF_KEY" | python3 -c '
import json, sys
flows = json.load(sys.stdin)
flow = next((f for f in flows if f.get("name") == "Basic Prompting"), None)
if flow is None:
    sys.exit("starter flow not found among: " + ", ".join(str(f.get("name")) for f in flows))
picked = False
for node in flow["data"]["nodes"]:
    data = node.get("data") or {}
    if data.get("type") == "LanguageModelComponent":
        data["node"]["template"]["model"]["value"] = [
            {"name": "gpt-4o-mini", "provider": "OpenAI", "category": "OpenAI", "icon": "OpenAI", "metadata": {}}
        ]
        picked = True
if not picked:
    sys.exit("no Language Model component in the starter flow")
json.dump({"name": "probe", "description": flow.get("description"), "data": flow["data"]}, sys.stdout)
' > "$BODY" || { echo "could not prepare the flow"; exit 1; }
FLOW="$(curl -sS "$B/api/v1/flows/" -H "x-api-key: $LF_KEY" -H 'Content-Type: application/json' --data-binary "@$BODY" \
  | python3 -c 'import json,sys; print(json.load(sys.stdin).get("id",""))')"
echo "flow: ${FLOW:-none}"
[ -n "$FLOW" ] || { docker logs --tail 30 langflow 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"; exit 1; }
curl -sS -m 120 "$B/api/v1/run/$FLOW?stream=false" -H "x-api-key: $LF_KEY" -H 'Content-Type: application/json' \
  -d '{"input_value":"Say hi","input_type":"chat","output_type":"chat"}' | head -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
echo
sleep 8
docker logs --tail 15 langflow 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
