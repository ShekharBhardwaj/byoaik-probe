#!/usr/bin/env bash
# DeerFlow, the latest release from its repository, installed with uv as its
# Makefile does and run through DeerFlowClient, the project's own way to use the
# agent without its web servers. The configuration is the project's
# config.example.yaml with its own OpenAI example added as the model, reading
# the key from OPENAI_API_KEY. One message is sent.
set -u
cd "$HOME/work/deer-flow"
python3 - <<'PY'
import re
text = open("config.example.yaml").read()
model = """models:
  - name: gpt-4o-mini
    display_name: GPT-4o mini
    use: langchain_openai:ChatOpenAI
    model: gpt-4o-mini
    api_key: $OPENAI_API_KEY
    max_retries: 1
"""
open("config.yaml", "w").write(re.sub(r"(?m)^models:[^\n]*\n", model, text, count=1))
PY
[ -f extensions_config.json ] || cp extensions_config.example.json extensions_config.json
cd backend
export DEER_FLOW_CONFIG_PATH="$HOME/work/deer-flow/config.yaml"
export DEER_FLOW_EXTENSIONS_CONFIG_PATH="$HOME/work/deer-flow/extensions_config.json"
timeout 150 uv run --no-sync python -c "
from deerflow.client import DeerFlowClient
print(DeerFlowClient(thinking_enabled=False).chat('Say hi', thread_id='probe'))"
exit 0
