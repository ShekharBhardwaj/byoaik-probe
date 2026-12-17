#!/usr/bin/env bash
# Kong Gateway, run from its Docker image without a database. Its config file
# puts the ai-proxy plugin on one route, with OpenAI as the provider and the
# key in the plugin's settings, and one chat request is sent through that route.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
D="$HOME/kong"; mkdir -p "$D"; chmod 755 "$D"
cat > "$D/kong.yml" <<YAML
_format_version: "3.0"
services:
  - name: openai
    url: https://api.openai.com
    routes:
      - name: chat
        paths: ["/chat"]
    plugins:
      - name: ai-proxy
        config:
          route_type: llm/v1/chat
          auth:
            header_name: Authorization
            header_value: "Bearer $OPENAI_API_KEY"
          model:
            provider: openai
            name: gpt-4o-mini
YAML
chmod 644 "$D/kong.yml"
docker run -d --name kong --network "$PROBE_NET" -p 127.0.0.1:8000:8000 \
  -v "$D/kong.yml:/kong.yml:ro" -e KONG_DATABASE=off ${KONG_ANONYMOUS_REPORTS:+-e KONG_ANONYMOUS_REPORTS="$KONG_ANONYMOUS_REPORTS"} -e KONG_DECLARATIVE_CONFIG=/kong.yml \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e KONG_LUA_SSL_TRUSTED_CERTIFICATE=/probe-ca.crt \
  kong:latest > /dev/null
B=http://127.0.0.1:8000
for _ in $(seq 1 45); do [ "$(curl -s -o /dev/null -w '%{http_code}' -m 5 "$B/")" = 404 ] && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/" || { docker logs --tail 40 kong; exit 1; }
curl -sS -m 60 -w "\nchat: %{http_code}\n" "$B/chat" -H 'Content-Type: application/json' \
  -d '{"messages":[{"role":"user","content":"Say hi"}]}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
# Kong's usage report goes out on an hourly timer, so leave it running past one.
sleep 3720
docker logs --tail 20 kong 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
