#!/usr/bin/env bash
# Presenton, run from its Docker image as its README describes, with the key
# given the documented way: the LLM, OPENAI_API_KEY and OPENAI_MODEL
# environment variables of the container. Image generation is switched off
# with the documented DISABLE_IMAGE_GENERATION so only the text model is used.
# The script then does what a person does on first open: create the first
# (administrator) account, sign in, and ask for one presentation with a single
# slide through the app's own generation API.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
# The "Presenton community service" the README mentions is left at its default
# (on); nothing here turns it off.
set -u
S="$HOME/presenton-data"; mkdir -p "$S"; chmod -R 777 "$S"
docker run -d --name presenton --network "$PROBE_NET" -p 127.0.0.1:5001:80 \
  -v "$S:/app_data" \
  -e LLM=openai -e OPENAI_API_KEY="$OPENAI_API_KEY" -e OPENAI_MODEL=gpt-4o-mini \
  -e DISABLE_IMAGE_GENERATION=true \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  -e NODE_EXTRA_CA_CERTS=/probe-ca.crt \
  ghcr.io/presenton/presenton:latest > /dev/null
B=http://127.0.0.1:5001/api/v1
# The sign-in status page needs no account and answers once the server is up.
for _ in $(seq 1 120); do curl -sf -o /dev/null "$B/auth/status" && break; sleep 2; done
curl -sf "$B/auth/status" || { echo "server did not start"; docker logs --tail 40 presenton 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"; exit 1; }
echo
# First-run account, made up for this run only.
ACCOUNT='{"username":"probe","password":"probe-Password-1"}'
J="$(mktemp)"
# The page answers before the server behind it has finished starting, so wait for that too.
for _ in $(seq 1 45); do [ "$(curl -s -o /dev/null -w '%{http_code}' -m 10 "$B/auth/login" -H 'Content-Type: application/json' -d '{}')" != 502 ] && break; sleep 4; done
curl -sS -o /dev/null -w "create first account: %{http_code}\n" "$B/auth/setup" -H 'Content-Type: application/json' -d "$ACCOUNT"
curl -sS -o /dev/null -w "sign in: %{http_code}\n" -c "$J" "$B/auth/login" -H 'Content-Type: application/json' -d "$ACCOUNT"
# One slide, default template. The server asks the model for the outline first;
# with the made-up key the provider refuses and the server reports an error.
curl -sS -m 150 -w "\ngenerate: %{http_code}\n" -b "$J" "$B/ppt/presentation/generate" -H 'Content-Type: application/json' \
  -d '{"content":"Say hi","n_slides":1,"language":"English","template":"general","export_as":"pptx"}' | head -c 600
echo
rm -f "$J"
sleep 8
docker logs --tail 25 presenton 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
