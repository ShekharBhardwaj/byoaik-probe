#!/usr/bin/env bash
# llama-swap, run from its release binary. It mostly fronts local models, which
# need no key. This run uses its "peers" setting, the one place it handles a
# key: OpenAI is added as a remote peer with the key, and one chat request is
# sent through it.
set -u
cat > "$HOME/llama-swap.yaml" <<'YAML'
models: {}
peers:
  openai:
    proxy: https://api.openai.com
    apiKey: ${env.OPENAI_API_KEY}
    models:
      - gpt-4o-mini
YAML
llama-swap --config "$HOME/llama-swap.yaml" --listen 127.0.0.1:8089 > "$HOME/llama-swap.log" 2>&1 &
SERVER=$!
B=http://127.0.0.1:8089
for _ in $(seq 1 30); do curl -sf -o /dev/null -m 5 "$B/v1/models" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/v1/models" || { tail -30 "$HOME/llama-swap.log"; exit 1; }
curl -sS -m 60 -w "\nchat: %{http_code}\n" "$B/v1/chat/completions" -H 'Content-Type: application/json' \
  -d '{"model":"gpt-4o-mini","messages":[{"role":"user","content":"Say hi"}]}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 5
tail -n 15 "$HOME/llama-swap.log" | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
kill "$SERVER" 2>/dev/null
exit 0
