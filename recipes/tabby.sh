#!/usr/bin/env bash
# Tabby, run from its Docker image on CPU with no local model. The key is given
# the documented way, in the config file (config.toml under TABBY_ROOT, which
# is /data in the image): OpenAI is named there as the remote chat model.
# The embedding model is also pointed at OpenAI. Without that, Tabby downloads
# a local embedding model and starts a llama.cpp server for it.
# A new server refuses /v1 requests until an account exists. So the script
# registers the first user (the owner) through the web page's own GraphQL API,
# reads that user's token, and sends one chat request through the server.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
D="$HOME/tabby-data"; mkdir -p "$D"; chmod 777 "$D"
cat > "$D/config.toml" <<TOML
[model.chat.http]
kind = "openai/chat"
model_name = "gpt-4o-mini"
api_endpoint = "https://api.openai.com/v1"
api_key = "$OPENAI_API_KEY"

[model.embedding.http]
kind = "openai/embedding"
model_name = "text-embedding-3-small"
api_endpoint = "https://api.openai.com/v1"
api_key = "$OPENAI_API_KEY"
TOML
docker run -d --name tabby --network "$PROBE_NET" -p 127.0.0.1:8090:8080 -v "$D:/data" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt \
  tabbyml/tabby serve --device cpu > /dev/null
B=http://127.0.0.1:8090
# /v1/health answers 401 until there is a token, so any HTTP answer means the server is up.
for _ in $(seq 1 90); do
  [ "$(curl -s -o /dev/null -m 5 -w '%{http_code}' "$B/v1/health")" != "000" ] && break; sleep 2
done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/v1/health" || { docker logs --tail 40 tabby 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"; exit 1; }
H='Content-Type: application/json'
tok() { python3 -c 'import json,sys
try:
    d=json.load(sys.stdin)
    if d.get("errors"): print("graphql errors:", json.dumps(d["errors"])[:300], file=sys.stderr)
    for k in sys.argv[1:]: d=d[k]
    print(d)
except Exception as e: print(""); print("parse failed", e, file=sys.stderr)' "$@"; }
JWT="$(curl -sS -m 30 "$B/graphql" -H "$H" \
  -d '{"query":"mutation { register(email: \"probe@example.com\", password1: \"Probe-Pass1!\", password2: \"Probe-Pass1!\", name: \"probe\") { accessToken } }"}' \
  | tok data register accessToken)"
echo "registered: $([ -n "$JWT" ] && echo yes || echo no)"
TOKEN="$(curl -sS -m 30 "$B/graphql" -H "$H" -H "Authorization: Bearer $JWT" \
  -d '{"query":"query { me { authToken } }"}' | tok data me authToken)"
echo "auth token: $([ -n "$TOKEN" ] && echo yes || echo no)"
# The server also accepts the sign-in token on /v1, so fall back to it.
[ -n "$TOKEN" ] || TOKEN="$JWT"
curl -sS -o /dev/null -w "health: %{http_code}\n" -m 10 "$B/v1/health" -H "Authorization: Bearer $TOKEN"
curl -sS -N -m 60 -w "\nchat: %{http_code}\n" "$B/v1/chat/completions" -H "$H" -H "Authorization: Bearer $TOKEN" \
  -d '{"model":"gpt-4o-mini","messages":[{"role":"user","content":"Say hi"}]}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 8
docker logs --tail 25 tabby 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
