#!/usr/bin/env bash
# Prompt flow, run through a one-message prompty file that names OpenAI and
# takes the key from the environment, as its documentation shows.
set -u
cat > "$HOME/probe.prompty" <<'P'
---
name: probe
model:
  api: chat
  configuration:
    type: openai
    model: gpt-4o-mini
    api_key: ${env:OPENAI_API_KEY}
  parameters:
    max_tokens: 64
inputs:
  question:
    type: string
---
user:
{{question}}
P
"$HOME/venv/bin/python" -c "import os; from promptflow.core import Prompty; print(Prompty.load(source=os.path.expanduser('~/probe.prompty'))(question='Say hi'))" 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
