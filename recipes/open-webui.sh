#!/usr/bin/env bash
# Open WebUI, run as a server on this machine and driven through the same
# HTTP calls its web page makes: create the first (admin) account, save an
# OpenAI key in the connection settings, list models, send one chat message.
# The key is never given to the server's environment; it is entered the way a
# person would enter it in Settings.
set -u
export DATA_DIR="$HOME/owui-data" WEBUI_SECRET_KEY=probe-secret
B=http://127.0.0.1:3000
open-webui serve --port 3000 > owui.log 2>&1 &
SERVER=$!
for _ in $(seq 1 120); do curl -sf -o /dev/null "$B/api/version" && break; sleep 2; done
curl -sf "$B/api/version" || { echo "server did not start"; tail -30 owui.log; exit 1; }
echo
TOKEN="$(curl -sS "$B/api/v1/auths/signup" -H 'Content-Type: application/json' \
  -d '{"name":"Probe","email":"probe@example.com","password":"probe-Password-1"}' \
  | python3 -c 'import json,sys; print(json.load(sys.stdin).get("token",""))')"
[ -n "$TOKEN" ] || { echo "sign-up failed"; tail -30 owui.log; exit 1; }
echo "signed up"
curl -sS -o /dev/null -w "save key: %{http_code}\n" "$B/openai/config/update" -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d "{\"ENABLE_OPENAI_API\":true,\"OPENAI_API_BASE_URLS\":[\"https://api.openai.com/v1\"],\"OPENAI_API_KEYS\":[\"$OPENAI_API_KEY\"],\"OPENAI_API_CONFIGS\":{}}"
curl -sS -o /dev/null -w "list models: %{http_code}\n" -m 60 "$B/api/models" -H "Authorization: Bearer $TOKEN"
curl -sS -m 60 "$B/api/chat/completions" -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"model":"gpt-4o-mini","messages":[{"role":"user","content":"Say hi"}]}' | head -c 300
echo
sleep 8
kill "$SERVER" 2>/dev/null
exit 0
