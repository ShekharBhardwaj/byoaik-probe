#!/usr/bin/env bash
# New API, run from its Docker image as its README describes, and driven
# through the HTTP calls its admin page makes: finish first-run setup, sign in,
# add an OpenAI channel with the key, then use the page's own "test channel"
# button, which sends one request to the provider.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
D="$HOME/new-api"; mkdir -p "$D"; chmod 777 "$D"
docker run -d --name new-api --network "$PROBE_NET" -p 127.0.0.1:3000:3000 -e TZ=UTC -v "$D:/data" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt \
  calciumion/new-api:latest > /dev/null
B=http://127.0.0.1:3000
for _ in $(seq 1 60); do curl -sf -o /dev/null -m 5 "$B/api/status" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/api/status" || { docker logs --tail 40 new-api; exit 1; }
J="$HOME/new-api.cookies"; H='Content-Type: application/json'
curl -sS -m 30 "$B/api/setup" -H "$H" -d '{"username":"probeadmin","password":"probe-Password-1","confirmPassword":"probe-Password-1","SelfUseModeEnabled":true,"DemoSiteEnabled":false}' | head -c 200; echo
LOGIN="$(curl -sS -m 30 -c "$J" "$B/api/user/login" -H "$H" -d '{"username":"probeadmin","password":"probe-Password-1"}')"
read -r ID TOKEN <<< "$(printf '%s' "$LOGIN" | python3 -c 'import json,sys
try:
    d=json.load(sys.stdin).get("data") or {}
    u=d.get("user") if isinstance(d.get("user"),dict) else d
    print(u.get("id",""), d.get("access_token") or d.get("token") or "-", file=sys.stdout)
    print("login fields:", ",".join(sorted(d.keys())), file=sys.stderr)
except Exception as e: print("", "-"); print("login parse failed", e, file=sys.stderr)')"
echo "signed in as user: ${ID:-none}"
A=(-b "$J" -H "New-Api-User: $ID"); [ "$TOKEN" = "-" ] || A+=(-H "Authorization: Bearer $TOKEN")
curl -sS -m 30 "${A[@]}" "$B/api/channel/" -H "$H" \
  -d "{\"mode\":\"single\",\"channel\":{\"type\":1,\"name\":\"openai\",\"key\":\"$OPENAI_API_KEY\",\"models\":\"gpt-4o-mini\",\"group\":\"default\",\"base_url\":\"\"}}" | head -c 200; echo
CH="$(curl -sS -m 30 "${A[@]}" "$B/api/channel/?p=1&page_size=10" \
  | python3 -c 'import json,sys
try:
    d=json.load(sys.stdin).get("data") or {}
    items=d.get("items") if isinstance(d,dict) else d
    print(items[0]["id"])
except Exception: print("")')"
echo "channel: ${CH:-none}"
curl -sS -m 60 "${A[@]}" "$B/api/channel/test/$CH?model=gpt-4o-mini" | head -c 300 | sed "s/$OPENAI_API_KEY/<test key>/g"; echo
sleep 8
docker logs --tail 20 new-api 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
