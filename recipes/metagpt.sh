#!/usr/bin/env bash
# MetaGPT, from PyPI, with the key in ~/.metagpt/config2.yaml, where its README
# says to put it. One requirement is given to its command line with a single
# round.
set -u
mkdir -p ~/.metagpt
cat > ~/.metagpt/config2.yaml <<YAML
llm:
  api_type: "openai"
  model: "gpt-4-turbo"
  base_url: "https://api.openai.com/v1"
  api_key: "$OPENAI_API_KEY"
YAML
timeout 200 ~/venv/bin/metagpt "Say hi" --n-round 1
exit 0
