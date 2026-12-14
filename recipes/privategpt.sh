#!/usr/bin/env bash
# PrivateGPT 1.x, run from its published Docker image (zylonai/private-gpt) as
# its Docker install page describes. PrivateGPT no longer has settings profiles
# per provider: it talks to one OpenAI-compatible server, and when
# OPENAI_API_BASE is left unset that server is https://api.openai.com/v1.
# The key is given the documented way, the OPENAI_API_KEY environment variable.
# On start the server asks the provider for its model list with that key. A
# made-up key gets no list back, so one model (gpt-4o-mini) is also declared
# through the PGPT_MODELS_<ID>_<FIELD> environment variables the settings
# loader reads. Then one message is sent to the server's own messages API
# (POST /v1/messages, it follows the Anthropic API shape), which the server
# turns into a chat completions call to the provider.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
# Host port 8090 is used because the probe's own proxy listens on 8080.
set -u
docker run -d --name privategpt --network "$PROBE_NET" -p 127.0.0.1:8090:8080 \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  -e OPENAI_API_KEY="$OPENAI_API_KEY" \
  -e PGPT_MODELS_PROBE_NAME=gpt-4o-mini -e PGPT_MODELS_PROBE_TYPE=llm -e PGPT_MODELS_PROBE_MODE=openai \
  -e PGPT_MODELS_PROBE_TOKENIZER_MODE=estimator \
  zylonai/private-gpt:latest > /dev/null
B=http://127.0.0.1:8090
# /health answers only after startup (model discovery included) has finished.
for _ in $(seq 1 150); do curl -sf -o /dev/null -m 5 "$B/health" && break; sleep 2; done
curl -sS -o /dev/null -m 10 -w "health: %{http_code}\n" "$B/health" || echo "server did not answer, continuing to the logs"
curl -sS -m 30 -w "\nlist models: %{http_code}\n" "$B/v1/models" | head -c 400
echo
curl -sS -m 90 -w "\nmessage: %{http_code}\n" "$B/v1/messages" -H 'Content-Type: application/json' \
  -d '{"model":"gpt-4o-mini","max_tokens":64,"messages":[{"role":"user","content":"Say hi"}]}' | tail -c 600
echo
sleep 8
docker logs --tail 40 privategpt 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
