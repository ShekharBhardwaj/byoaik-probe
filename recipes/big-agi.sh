#!/usr/bin/env bash
# big-AGI, run from its Docker image with no key on the server, the way a person
# who brings their own key uses it. The page is opened in a browser and the key
# is typed into its model setup (recipes/big-agi.browser.mjs).
# $PROBE_NET is the watched Docker network, $PROBE_CA the certificate bundle a
# container needs in order to be read by the probe, $PROBE_BROWSER the browser
# image.
set -u
docker run -d --name bigagi --network "$PROBE_NET" -p 127.0.0.1:3000:3000 \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt \
  ghcr.io/enricoros/big-agi:latest > /dev/null
B=http://127.0.0.1:3000
for _ in $(seq 1 60); do curl -sf -o /dev/null -m 5 "$B/" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/" || { docker logs --tail 40 bigagi; exit 1; }
docker run --rm --network "$PROBE_NET" -e APP=http://bigagi:3000 -e PROBE_KEY="$OPENAI_API_KEY" \
  -v "$PWD/big-agi.browser.mjs:/probe/steps.mjs:ro" "$PROBE_BROWSER" node steps.mjs
sleep 4
docker logs --tail 12 bigagi 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
