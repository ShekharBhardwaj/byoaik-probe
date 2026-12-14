#!/usr/bin/env bash
# bolt.diy, run from the Docker image the project publishes (the same image its
# Dockerfile builds, started with its own "dockerstart" command) and driven
# through the HTTP calls its web page makes.
# The key is given both ways the project supports:
#   1. OPENAI_API_KEY in the container's environment, as the Dockerfile and
#      docker-compose.yaml describe.
#   2. the "apiKeys" cookie, which is where the web page keeps a key typed
#      into its settings and how it sends that key to the server.
# Three requests are made: the "enhance prompt" call with the environment key
# only, the same call with the cookie, and the plain one-shot model call.
# Each one selects provider OpenAI and model gpt-4o-mini.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe. The server side of this
# app runs inside workerd (the Cloudflare Workers runtime, started by Node), so
# the bundle is given to Node and is also put in place of the system bundle.
set -u
IMG=ghcr.io/stackblitz-labs/bolt.diy:latest
docker run -d --name bolt-diy --network "$PROBE_NET" -p 127.0.0.1:5173:5173 \
  -e OPENAI_API_KEY="$OPENAI_API_KEY" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" \
  -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt \
  "$IMG" > /dev/null
B=http://127.0.0.1:5173
# The health route is answered by the app's own server code, not by a static page.
for _ in $(seq 1 120); do curl -sf -o /dev/null -m 5 "$B/api/health" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 10 "$B/api/health" || echo "server did not answer the health check"
# Does the server see a key in its environment? Prints {"isSet":true} or false.
curl -sS -m 20 -w "\nenv key check: %{http_code}\n" "$B/api/check-env-key?provider=OpenAI" | tail -c 200
BODY='{"message":"Say hi","model":"gpt-4o-mini","provider":{"name":"OpenAI"}}'
# 1. Enhance prompt, key from the environment only.
curl -sS -m 60 -w "\nenhance (env key): %{http_code}\n" "$B/api/enhancer" \
  -H 'Content-Type: application/json' -d "$BODY" | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
# 2. The same call with the key in the cookie the web page would send.
COOKIE="apiKeys=$(python3 -c 'import json,os,urllib.parse; print(urllib.parse.quote(json.dumps({"OpenAI": os.environ["OPENAI_API_KEY"]}), safe=""))')"
curl -sS -m 60 -w "\nenhance (cookie key): %{http_code}\n" "$B/api/enhancer" \
  -H 'Content-Type: application/json' -H "Cookie: $COOKIE" -d "$BODY" | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
# 3. The one-shot model call. This route is rate limited by client address and
# reads that address from the CF-Connecting-IP header, which Cloudflare would
# add in a real deployment, so the header is supplied here.
curl -sS -m 60 -w "\nllmcall: %{http_code}\n" "$B/api/llmcall" \
  -H 'Content-Type: application/json' -H "Cookie: $COOKIE" -H 'CF-Connecting-IP: 127.0.0.1' \
  -d '{"system":"You are a helpful assistant.","message":"Say hi","model":"gpt-4o-mini","provider":{"name":"OpenAI"},"streamOutput":false}' \
  | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 8
docker logs --tail 30 bolt-diy 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-240
exit 0
