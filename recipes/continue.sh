#!/usr/bin/env bash
# Continue in its final versions: the VS Code extension and the command-line tool.
#
# 1. The extension runs in code-server, which is VS Code in a browser, installed
#    there from Open VSX. The key is typed into its own setup screen and one chat
#    message is sent (recipes/continue.browser.mjs).
# 2. What the setup screen saved on the disk is shown.
# 3. The command-line tool is asked one question with the same key.
#
# The editor's own telemetry is off, so that what is left is Continue's. That
# hides nothing of Continue's: these versions have no code that reports usage,
# and a run with the editor's telemetry on showed no other host of Continue's.
# Runs before 24 December 2026 used the command-line tool alone.
#
# $PROBE_NET is the watched Docker network and $PROBE_BROWSER the browser image.
set -u

# Extensions trust the certificates installed on the system, so the probe's goes
# there. Port 3000, because ports 80 and 443 on this network go to the recorder.
docker run -d --name code --network "$PROBE_NET" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" \
  -e NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-certificates.crt -v continue-home:/home/coder --entrypoint code-server \
  codercom/code-server:latest --auth none --bind-addr 127.0.0.1:3000 --disable-update-check --disable-telemetry /home/coder/project > /dev/null
sleep 8
# Extension pages open only on a secure origin, so the browser shares the
# editor's network and opens it as localhost.
timeout 200 docker run --rm --network container:code -e APP=http://localhost:3000 -e PROBE_KEY="$OPENAI_API_KEY" \
  -v "$PWD/continue.browser.mjs:/probe/steps.mjs:ro" "$PROBE_BROWSER" node steps.mjs
echo "--- what the setup screen saved in ~/.continue"
docker exec code sh -c 'cd ~/.continue && ls -l config.yaml && head -8 config.yaml'

echo "--- the command-line tool"
cat > cn.yaml <<'YAML'
name: probe
version: 0.0.1
schema: v1
models:
  - name: probe
    provider: openai
    model: gpt-4.1-mini
    apiKey: ${{ secrets.OPENAI_API_KEY }}
    roles: [chat]
YAML
docker run --rm --network "$PROBE_NET" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -v "$PROBE_CA:/probe-ca.crt:ro" \
  -e OPENAI_API_KEY -v "$PWD/cn.yaml:/cn.yaml:ro" byoaik-probe-cn timeout 60 cn -p 'Say hi' --config /cn.yaml 2>&1 | tail -5 | cut -c1-300
exit 0
