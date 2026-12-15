#!/usr/bin/env bash
# Higress AI gateway, run from the project's all-in-one Docker image the way
# its get-ai-gateway.sh installer does: one container, a data folder mounted at
# /data, and an env file with CONFIG_TEMPLATE=ai-gateway and the provider key.
# The key is given the documented way, as OPENAI_API_KEY in that env file. On
# first start the image writes the ai-proxy plugin settings from it (OpenAI
# provider, key in apiTokens) and a route for models named gpt-*.
# One chat request is then sent to the gateway with no key at all; the gateway
# adds the key and forwards the request to api.openai.com.
# The gateway is Envoy. With the settings the image writes, Envoy opens TLS to
# the provider with the right server name but does not check the certificate
# (VERIFY_CERTIFICATE_AT_CLIENT is off by default), so the probe can read the
# request. The certificate bundle is mounted over the system one all the same.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
IMG=higress-registry.us-west-1.cr.aliyuncs.com/higress/all-in-one:latest
D="$HOME/higress"; mkdir -p "$D/logs"; chmod 777 "$D" "$D/logs"
# The same file get-ai-gateway.sh writes as default.cfg, with its default model
# patterns, so that only gpt-*, o1-* and o3-* models go to OpenAI.
cat > "$D/default.cfg" <<CFG
MODE=full
CONFIG_TEMPLATE=ai-gateway
GATEWAY_HTTP_PORT=8080
GATEWAY_HTTPS_PORT=8443
CONSOLE_PORT=8001
PLUGIN_REGISTRY=higress-registry.us-west-1.cr.aliyuncs.com
OPENAI_API_KEY=$OPENAI_API_KEY
DASHSCOPE_MODELS=qwen*
DEEPSEEK_MODELS=deepseek-*
MOONSHOT_MODELS=moonshot-*,kimi-*
ZHIPUAI_MODELS=GLM-*,glm-*
MINIMAX_MODELS=abab-*,MiniMax-*,minimax-*
AZURE_MODELS=gpt-*,o1-*,o3-*
BEDROCK_MODELS=*
VERTEX_MODELS=gemini-*
OPENAI_MODELS=gpt-*,o1-*,o3-*
OPENROUTER_MODELS=*
YI_MODELS=yi-*
AI360_MODELS=360GPT-*
BAICHUAN_MODELS=Baichuan*
BAIDU_MODELS=ERNIE-*
CLAUDE_MODELS=claude-*
CLOUDFLARE_MODELS=*
COHERE_MODELS=command*
DEEPL_MODELS=*
DIFY_MODELS=*
DOUBAO_MODELS=doubao-*
FIREWORKS_MODELS=*
GITHUB_MODELS=*
GEMINI_MODELS=gemini-*
GROK_MODELS=grok-*
GROQ_MODELS=*
MISTRAL_MODELS=mistral-*,open-mistral-*
OLLAMA_MODELS=llama*,codellama*
SPARK_MODELS=*
STEPFUN_MODELS=step-*
HUNYUAN_MODELS=hunyuan-*
TOGETHERAI_MODELS=*
CFG
# Host port 8090 is used because the probe's own proxy holds 8080.
docker run -d --name higress --network "$PROBE_NET" -p 127.0.0.1:8090:8080 \
  --env-file "$D/default.cfg" \
  --mount "type=bind,source=$D,target=/data" \
  --mount "type=bind,source=$D/logs,target=/var/log/proxy" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt \
  "$IMG" > /dev/null
B=http://127.0.0.1:8090
chat() {
  curl -sS -m 60 -o "$D/chat.out" -w '%{http_code}' "$B/v1/chat/completions" -H 'Content-Type: application/json' \
    -d '{"model":"gpt-4o-mini","messages":[{"role":"user","content":"Say hi"}]}' 2>/dev/null
}
# The gateway answers nothing, then 404 or 503, until its routes and plugins
# are loaded. Keep asking until the provider's own answer comes back (401 for
# the made-up key).
code=000
for i in $(seq 1 120); do
  code=$(chat)
  case "$code" in 000|404|502|503|504) sleep 3 ;; *) break ;; esac
done
echo "chat: $code (after $i tries)"
tail -c 400 "$D/chat.out" 2>/dev/null | sed "s/$OPENAI_API_KEY/<test key>/g"; echo
# Once more a little later, in case the first answer came before the ai-proxy
# plugin was loaded.
sleep 6
echo "chat again: $(chat)"
tail -c 400 "$D/chat.out" 2>/dev/null | sed "s/$OPENAI_API_KEY/<test key>/g"; echo
sleep 8
docker exec higress sh -c 'tail -n 8 /var/log/higress/gateway.log; tail -n 6 /var/log/higress/apiserver.log; tail -n 6 /var/log/higress/controller.log' 2>&1 \
  | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-300
docker logs --tail 15 higress 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
