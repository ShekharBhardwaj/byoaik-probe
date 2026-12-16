#!/usr/bin/env bash
# Open TutorAI, built from the project's repository with its own Dockerfile and
# driven through the HTTP calls its web page makes: create the first account
# (which is the admin), save OpenAI's address and the key in the provider
# settings, check the connection, send one chat message. Ollama, which the
# compose file can start next to it, is left out, as its README describes for
# using an OpenAI-compatible provider.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name tutorai --network "$PROBE_NET" -p 127.0.0.1:18080:8080 \
  -e SECRET_KEY="$(openssl rand -hex 32)" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  probe-open-tutorai > /dev/null
B=http://127.0.0.1:18080
for _ in $(seq 1 150); do curl -sf -o /dev/null -m 5 "$B/health" && break; sleep 2; done
curl -sS -o /dev/null -w "health: %{http_code}\n" -m 10 "$B/health" || { docker logs --tail 60 tutorai; exit 1; }
J='Content-Type: application/json'
TOKEN="$(curl -sS "$B/api/v1/auths/signup" -H "$J" -d '{"name":"Probe","email":"probe@example.com","password":"probe-Password-1"}' \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d.get("token") or d.get("access_token") or "")')"
[ -n "$TOKEN" ] || { echo "sign-up failed"; docker logs --tail 40 tutorai; exit 1; }
echo "signed up"
A="Authorization: Bearer $TOKEN"
curl -sS -o /dev/null -w "save key: %{http_code}\n" "$B/api/v1/providers/openai/config/update" -H "$A" -H "$J" \
  -d "{\"ENABLE_OPENAI_API\":true,\"OPENAI_API_BASE_URLS\":[\"https://api.openai.com/v1\"],\"OPENAI_API_KEYS\":[\"$OPENAI_API_KEY\"]}"
curl -sS -m 60 -w "\nlist models: %{http_code}\n" "$B/api/v1/providers/openai/models" -H "$A" | sed "s/$OPENAI_API_KEY/<test key>/g" | tail -c 300
curl -sS -m 60 -w "\nchat: %{http_code}\n" "$B/api/v1/providers/openai/chat/completions" -H "$A" -H "$J" \
  -d '{"model":"gpt-4o-mini","stream":false,"messages":[{"role":"user","content":"Say hi"}]}' | sed "s/$OPENAI_API_KEY/<test key>/g" | tail -c 400
sleep 8
docker logs --tail 25 tutorai 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
