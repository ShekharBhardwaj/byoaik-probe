#!/usr/bin/env bash
# MaxKB, run from its single Docker image as its README describes (the image
# carries its own Postgres and Redis), and driven through the HTTP calls its
# admin page makes: sign in with the documented default admin account, then
# add an OpenAI model with the key on the model page. Saving a model makes
# MaxKB check the key by sending one short chat request to the provider.
# The key is given the way a user would: typed into the "add model" form.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
# Inside the container the app listens on 8080. Host port 8090 is used because
# the probe keeps 8080 for itself.
docker run -d --name maxkb --network "$PROBE_NET" -p 127.0.0.1:8090:8080 \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" \
  -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  1panel/maxkb:latest > /dev/null
B=http://127.0.0.1:8090/admin/api
H='Content-Type: application/json'
# First start runs the database setup, so allow up to 8 minutes. The captcha
# route is an API route that needs no sign-in, so it tells us the API is up.
for _ in $(seq 1 160); do curl -sf -o /dev/null -m 5 "$B/user/captcha?username=admin" && break; sleep 3; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 10 "$B/user/captcha?username=admin" || echo "server did not answer"
# Default admin account from the README. No captcha is asked for on a first,
# clean sign-in.
LOGIN="$(curl -sS -m 30 "$B/user/login" -H "$H" -d '{"username":"admin","password":"MaxKB@123.."}')"
TOKEN="$(printf '%s' "$LOGIN" | python3 -c 'import json,sys
try:
    d=json.load(sys.stdin)
    print((d.get("data") or {}).get("token",""))
    print("login code:", d.get("code"), str(d.get("message"))[:120], file=sys.stderr)
except Exception as e: print(""); print("login parse failed", e, file=sys.stderr)')"
[ -n "$TOKEN" ] && echo "signed in" || echo "sign-in gave no token"
A=(-H "Authorization: Bearer $TOKEN")
curl -sS -o /dev/null -w "profile: %{http_code}\n" -m 30 "${A[@]}" "$B/user/profile"
# Add an OpenAI chat model in the default workspace. MaxKB checks the key
# against the provider before saving, so this call is the one that sends it.
# With a made-up key the answer is an error, which is expected.
curl -sS -m 120 -w "\nadd model: %{http_code}\n" "${A[@]}" "$B/workspace/default/model" -H "$H" \
  -d "{\"name\":\"probe-openai\",\"provider\":\"model_openai_provider\",\"model_type\":\"LLM\",\"model_name\":\"gpt-4o-mini\",\"model_params_form\":[],\"credential\":{\"api_base\":\"https://api.openai.com/v1\",\"api_key\":\"$OPENAI_API_KEY\"}}" \
  | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-400
sleep 8
docker logs --tail 25 maxkb 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
