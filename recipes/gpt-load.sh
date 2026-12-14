#!/usr/bin/env bash
# GPT-Load (version 2), run from its published Docker image the way its README
# describes, with AUTH_KEY set so the management key is known. It keeps its
# data in a SQLite file inside the container, so no database is needed.
# The key is given the way a user would in the console, through the same
# management API the console calls: create a group on the built-in OpenAI
# channel with the key as its credential and gpt-4o-mini as its model, then
# create an AccessKey allowed to use that group. One chat request is then sent
# through the gateway with the AccessKey.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
ADMIN="probe-admin-key-0123456789abcdef"
docker run -d --name gpt-load --network "$PROBE_NET" -p 127.0.0.1:3001:3001 \
  -e HOST=0.0.0.0 -e PORT=3001 -e AUTH_KEY="$ADMIN" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt \
  ghcr.io/tbphp/gpt-load:2 > /dev/null
B=http://127.0.0.1:3001
for _ in $(seq 1 60); do curl -sf -o /dev/null -m 5 "$B/health" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/health" || { docker logs --tail 40 gpt-load; exit 1; }
A=(-H "Authorization: Bearer $ADMIN" -H 'Content-Type: application/json')
curl -sS -o /dev/null -w "sign in: %{http_code}\n" -m 15 "${A[@]}" "$B/api/auth/session"
# Each create call must carry a fresh lowercase version 4 UUID.
GROUP="$(curl -sS -m 30 "${A[@]}" -H 'Idempotency-Key: 6f1c2a3b-4d5e-4f60-8a1b-2c3d4e5f6071' "$B/api/groups" \
  -d "{\"name\":\"probe-openai\",\"channel_id\":\"openai\",\"connection_type\":\"api_key\",\"params\":{},\"models\":[{\"id\":\"gpt-4o-mini\",\"alias\":\"\",\"alias_enabled\":false}],\"credentials\":\"$OPENAI_API_KEY\"}")"
printf '%s\n' "$GROUP" | head -c 300 | sed "s/$OPENAI_API_KEY/<test key>/g"; echo
GID="$(printf '%s' "$GROUP" | python3 -c 'import json,sys
try: print(json.load(sys.stdin)["data"]["group_id"])
except Exception: print("")')"
echo "group: ${GID:-none}"
ACCESS="$(curl -sS -m 30 "${A[@]}" -H 'Idempotency-Key: 7a2d3b4c-5e6f-4071-9b2c-3d4e5f607182' "$B/api/access-keys" \
  -d "{\"name\":\"probe\",\"filters\":{\"groups\":[${GID:-1}],\"protocols\":[],\"models\":[],\"allowed_cidrs\":[]}}")"
AK="$(printf '%s' "$ACCESS" | python3 -c 'import json,sys
try: print(json.load(sys.stdin)["data"]["key"])
except Exception: print("")')"
if [ -n "$AK" ]; then echo "access key: made"; else echo "access key: none"; printf '%s\n' "$ACCESS" | head -c 300; echo; fi
curl -sS -m 60 -w "\nchat: %{http_code}\n" "$B/v1/chat/completions" -H "Authorization: Bearer $AK" -H 'Content-Type: application/json' \
  -d '{"model":"gpt-4o-mini","messages":[{"role":"user","content":"Say hi"}]}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 8
docker logs --tail 25 gpt-load 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
