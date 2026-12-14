#!/usr/bin/env bash
# OpenManus, installed from its repository as its README describes. Its config
# file is written with OpenAI as the model provider and the test key, then one
# prompt is run. It refuses to start without a value for its optional Daytona
# sandbox key, so a placeholder is given.
set -u
cd "$HOME/OpenManus"
cat > config/config.toml <<TOML
[llm]
model = "gpt-4o"
base_url = "https://api.openai.com/v1"
api_key = "$OPENAI_API_KEY"
max_tokens = 1024
temperature = 0.0

[daytona]
daytona_api_key = "unused"
TOML
.venv/bin/python main.py --prompt 'Say hi' < /dev/null 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
