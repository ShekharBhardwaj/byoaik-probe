#!/usr/bin/env bash
# Deep Research (u14app), run from its Docker image with the key in the
# server's environment, as its README describes for server-side calls, and
# asked for one research report through its own /api/sse endpoint.
# The page's other mode, where the browser calls the provider itself, is not
# covered: the probe does not open a browser.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name deep-research --network "$PROBE_NET" -p 127.0.0.1:3333:3000 \
  -e OPENAI_API_KEY="$OPENAI_API_KEY" -e ACCESS_PASSWORD=probe-pass \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt \
  xiangfa/deep-research > /dev/null
B=http://127.0.0.1:3333
for _ in $(seq 1 60); do curl -sf -o /dev/null -m 5 "$B/" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/" || { docker logs --tail 40 deep-research; exit 1; }
curl -sS -m 90 -w "\nresearch: %{http_code}\n" "$B/api/sse" -H 'Content-Type: application/json' -H 'Authorization: Bearer probe-pass' \
  -d '{"query":"Say hi","provider":"openai","thinkingModel":"gpt-4o-mini","taskModel":"gpt-4o-mini","searchProvider":"model","maxResult":1}' | tail -c 600 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 5
docker logs --tail 20 deep-research 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
