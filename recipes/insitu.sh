#!/usr/bin/env bash
# Insitu, a desktop app: the Linux download of the project's latest release,
# started on a virtual screen inside a container on the watched network. The
# steps are in recipes/insitu.browser.mjs.
# $PROBE_NET is the watched Docker network, $PROBE_BROWSER the browser image
# (it holds Playwright, which also drives Electron apps) and $PROBE_CA the
# certificate bundle a container needs in order to be read by the probe.
set -u
docker run --rm --init --network "$PROBE_NET" --shm-size 1g -e PROBE_KEY="$OPENAI_API_KEY" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt \
  -v "$PWD/app:/app:ro" -v "$PWD/insitu.browser.mjs:/probe/steps.mjs:ro" ${PROBE_SHOTS:+-v "$PROBE_SHOTS:/shots"} \
  "$PROBE_BROWSER" xvfb-run -a -s "-screen 0 1400x1000x24" node steps.mjs
exit 0
