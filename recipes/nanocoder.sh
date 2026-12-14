#!/usr/bin/env bash
# Nanocoder reads agents.config.json from the working directory. The file is
# written with OpenAI as the one provider and the test key, then one prompt is
# run in its non-interactive mode, with the flag it asks for to trust the folder.
set -u
mkdir -p "$HOME/nc" && cd "$HOME/nc"
cat > agents.config.json <<JSON
{"nanocoder":{"providers":[{"name":"openai","baseUrl":"https://api.openai.com/v1","apiKey":"$OPENAI_API_KEY","models":["gpt-4o-mini"]}]}}
JSON
nanocoder --trust-directory --provider openai --model gpt-4o-mini run 'Say hi' < /dev/null 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
