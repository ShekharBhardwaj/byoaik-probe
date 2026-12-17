#!/usr/bin/env bash
# Portkey AI Gateway, run from its Docker image. The gateway holds no key of its
# own: the caller names the provider in a header and sends the key with the
# request. One chat request is sent through it.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name portkey --network "$PROBE_NET" -p 127.0.0.1:8787:8787 \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt portkeyai/gateway:latest > /dev/null
G=http://127.0.0.1:8787
for _ in $(seq 1 45); do curl -s -o /dev/null -m 3 "$G/" && break; sleep 2; done
curl -sS -m 60 -w "\nchat: %{http_code}\n" "$G/v1/chat/completions" -H 'Content-Type: application/json' \
  -H 'x-portkey-provider: openai' -H "Authorization: Bearer $OPENAI_API_KEY" \
  -d '{"model":"gpt-4o-mini","messages":[{"role":"user","content":"Say hi"}]}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 5
docker logs --tail 15 portkey 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
