#!/usr/bin/env bash
# Plano, run from its published Docker image, the same image and mounts its
# own "planoai up" command uses (config at /app/plano_config.yaml, keys passed
# as environment variables). The command itself is not used here because it
# starts the container on Docker's default network, and the test needs it on
# the watched one. The key is given the documented way: the config file names
# OpenAI as a model provider with access_key: $OPENAI_API_KEY, and the key is
# in the container's environment. One chat request is sent to the model
# listener on port 12000.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe. Plano's Envoy reads its
# trusted certificates from /etc/ssl/certs/ca-certificates.crt, so the bundle
# is mounted over that file.
set -u
D="$HOME/plano-data"; mkdir -p "$D"
cat > "$D/config.yaml" <<'YAML'
version: v0.3.0

listeners:
  - type: model
    name: model_1
    address: 0.0.0.0
    port: 12000

model_providers:
  - model: openai/gpt-4o-mini
    access_key: $OPENAI_API_KEY
    default: true
YAML
chmod 644 "$D/config.yaml"
docker run -d --name plano --network "$PROBE_NET" -p 127.0.0.1:12000:12000 \
  -v "$D/config.yaml:/app/plano_config.yaml:ro" \
  -e OPENAI_API_KEY="$OPENAI_API_KEY" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" \
  -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  katanemo/plano:0.4.40 > /dev/null
B=http://127.0.0.1:12000
# /healthz is answered by Envoy alone; /v1/models goes through to the service
# behind it, so that is the one to wait on.
for _ in $(seq 1 90); do curl -sf -o /dev/null -m 5 "$B/v1/models" && break; sleep 2; done
curl -sS -o /dev/null -w "healthz: %{http_code}\n" -m 5 "$B/healthz"
curl -sS -o /dev/null -w "models: %{http_code}\n" -m 5 "$B/v1/models"
curl -sS -m 90 -w "\nchat: %{http_code}\n" "$B/v1/chat/completions" -H 'Content-Type: application/json' \
  -d '{"model":"openai/gpt-4o-mini","messages":[{"role":"user","content":"Say hi"}]}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 8
docker logs --tail 40 plano 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
