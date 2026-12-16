#!/usr/bin/env bash
# MetaGPT, run from its published Docker image, which its install page offers.
# (The current PyPI release cannot be installed: it pins a version of lancedb
# that is no longer published.) The key goes in config2.yaml, where the README
# says to put it, and one requirement is given to its command line with a
# single round.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
cat > config2.yaml <<YAML
llm:
  api_type: "openai"
  model: "gpt-4-turbo"
  base_url: "https://api.openai.com/v1"
  api_key: "$OPENAI_API_KEY"
YAML
docker run --rm --name metagpt --network "$PROBE_NET" \
  -v "$PWD/config2.yaml:/app/metagpt/config/config2.yaml:ro" -v "$PWD/config2.yaml:/root/.metagpt/config2.yaml:ro" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  metagpt/metagpt:latest timeout 200 metagpt "Say hi" --n-round 1 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | tail -40 | cut -c1-260
exit 0
