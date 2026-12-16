#!/usr/bin/env bash
# Page Assist, the Chrome build from the project's release page (fetched in the
# install step), loaded into a browser. The steps are in
# recipes/page-assist.browser.mjs.
# $PROBE_NET is the watched Docker network and $PROBE_BROWSER the browser image.
set -u
docker run --rm --network "$PROBE_NET" -e APP=http://localhost -e PROBE_KEY="$OPENAI_API_KEY" \
  -v "$PWD/page-assist-ext:/ext:ro" -v "$PWD/page-assist.browser.mjs:/probe/steps.mjs:ro" "$PROBE_BROWSER" node steps.mjs
exit 0
