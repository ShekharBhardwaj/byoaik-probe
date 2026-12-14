#!/usr/bin/env bash
# Continue's command-line tool, run in its headless mode with a config file
# that names OpenAI as the one model provider and carries the test key.
set -u
cat > "$HOME/continue-config.yaml" <<YAML
name: probe
version: 1.0.0
schema: v1
models:
  - name: gpt-4o
    provider: openai
    model: gpt-4o
    apiKey: $OPENAI_API_KEY
    roles:
      - chat
YAML
cn -p 'Say hi' --config "$HOME/continue-config.yaml" 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
