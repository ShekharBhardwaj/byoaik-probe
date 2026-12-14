#!/usr/bin/env bash
# MetaGPT reads ~/.metagpt/config2.yaml. The file is written here with OpenAI
# as the provider and the test key, then its own LLM class is asked one thing.
set -u
mkdir -p "$HOME/.metagpt"
cat > "$HOME/.metagpt/config2.yaml" <<YAML
llm:
  api_type: "openai"
  model: "gpt-4o-mini"
  base_url: "https://api.openai.com/v1"
  api_key: "$OPENAI_API_KEY"
YAML
"$HOME/venv/bin/python" -c "import asyncio; from metagpt.llm import LLM; print(asyncio.run(LLM().aask('Say hi')))" 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
