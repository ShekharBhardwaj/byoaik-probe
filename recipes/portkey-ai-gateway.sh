#!/usr/bin/env bash
# Portkey AI Gateway, run locally with npx as its README describes. The gateway
# holds no key of its own: the caller names the provider in a header and sends
# the key with the request. One chat request is sent through it.
set -u
npx -y @portkey-ai/gateway > gateway.log 2>&1 &
G=http://127.0.0.1:8787
for _ in $(seq 1 45); do curl -s -o /dev/null -m 3 "$G/" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$G/" || { tail -n 30 gateway.log; exit 1; }
curl -sS -m 60 -w "\nchat: %{http_code}\n" "$G/v1/chat/completions" -H 'Content-Type: application/json' \
  -H 'x-portkey-provider: openai' -H "Authorization: Bearer $OPENAI_API_KEY" \
  -d '{"model":"gpt-4o-mini","messages":[{"role":"user","content":"Say hi"}]}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 5
tail -n 15 gateway.log | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
