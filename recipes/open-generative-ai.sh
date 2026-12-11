#!/usr/bin/env bash
# Open Generative AI, built from its repository with the project's own
# Dockerfile (the install step) and opened in a browser. The key is typed into
# the page and one image is asked for (recipes/open-generative-ai.browser.mjs).
# $PROBE_NET is the watched Docker network and $PROBE_BROWSER the browser image.
set -u
docker run -d --name oga --network "$PROBE_NET" -p 127.0.0.1:3001:3000 \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt \
  open-generative-ai > /dev/null
B=http://127.0.0.1:3001
for _ in $(seq 1 60); do curl -sf -o /dev/null -m 5 "$B/" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/" || { docker logs --tail 40 oga; exit 1; }
docker run --rm --network "$PROBE_NET" -e APP=http://oga:3000 -e PROBE_KEY="$MUAPI_API_KEY" \
  -v "$PWD/open-generative-ai.browser.mjs:/probe/steps.mjs:ro" "$PROBE_BROWSER" node steps.mjs
sleep 4
docker logs --tail 15 oga 2>&1 | sed "s/$MUAPI_API_KEY/<test key>/g" | cut -c1-220
exit 0
