#!/usr/bin/env bash
# AIRI, its web app, built from the project's latest release (the install step
# builds apps/stage-web, as the project's Dockerfile does) and served as static
# files by nginx. The page is opened in a browser and the key is typed into its
# first-run setup (recipes/airi.browser.mjs).
# $PROBE_NET is the watched Docker network and $PROBE_BROWSER the browser image.
set -u
# Port 3000, because ports 80 and 443 on this network go to the recording proxy.
echo 'server { listen 3000; root /usr/share/nginx/html; location / { try_files $uri $uri/ /index.html; } }' > airi.conf
docker run -d --name airi --network "$PROBE_NET" -v "$PWD/airi.conf:/etc/nginx/conf.d/default.conf:ro" -v "$PWD/airi/apps/stage-web/dist:/usr/share/nginx/html:ro" nginx:stable-alpine > /dev/null
sleep 3
# The page only starts on a secure origin, so the browser shares the web
# server's network and opens it as localhost, as a person running it would.
docker run --rm --network container:airi -e APP=http://localhost:3000 -e PROBE_KEY="$OPENAI_API_KEY" \
  -v "$PWD/airi.browser.mjs:/probe/steps.mjs:ro" "$PROBE_BROWSER" node steps.mjs
docker logs --tail 5 airi 2>&1 | cut -c1-200
exit 0
