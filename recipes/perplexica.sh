#!/usr/bin/env bash
# Vane (the project formerly named Perplexica), run from its Docker image as
# its README describes. The image also carries its own SearxNG search engine,
# so one container is enough. It is driven through the HTTP calls its setup
# screen and its documented search API make: add OpenAI as a provider with the
# key (the same call the setup screen sends), mark setup as done, then send one
# search question. The first thing a search does is ask the model to classify
# the question, so the key goes out before any web search happens.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
# The bundled search engine (SearxNG, Python) runs in the same container, so
# the certificate is also given as the system bundle and to Python.
docker run -d --name vane --network "$PROBE_NET" -p 127.0.0.1:3000:3000 \
  -v vane-data:/home/vane/data \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt \
  -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" -e REQUESTS_CA_BUNDLE=/probe-ca.crt -e CURL_CA_BUNDLE=/probe-ca.crt \
  itzcrazykns1337/vane:latest > /dev/null
B=http://127.0.0.1:3000/api; H='Content-Type: application/json'
# The container starts SearxNG first and only then the app, so wait on an API
# route of the app itself.
for _ in $(seq 1 120); do curl -sf -o /dev/null -m 5 "$B/providers" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 10 "$B/providers" || docker logs --tail 30 vane 2>&1 | cut -c1-220
PID="$(curl -sS -m 30 "$B/providers" -H "$H" \
  -d "{\"type\":\"openai\",\"name\":\"OpenAI\",\"config\":{\"apiKey\":\"$OPENAI_API_KEY\",\"baseURL\":\"https://api.openai.com/v1\"}}" \
  | python3 -c 'import json,sys
try: print((json.load(sys.stdin).get("provider") or {}).get("id",""))
except Exception: print("")')"
echo "provider: ${PID:-none}"
curl -sS -o /dev/null -w "finish setup: %{http_code}\n" -m 30 -X POST "$B/config/setup-complete"
# With a made-up key the provider refuses the request and the app then never
# finishes its answer, so this call is cut off after a minute. That is expected.
curl -sS -m 60 -w "\nsearch: %{http_code}\n" "$B/search" -H "$H" \
  -d "{\"chatModel\":{\"providerId\":\"$PID\",\"key\":\"gpt-4o-mini\"},\"embeddingModel\":{\"providerId\":\"$PID\",\"key\":\"text-embedding-3-small\"},\"optimizationMode\":\"speed\",\"sources\":[\"web\"],\"query\":\"Say hi\",\"history\":[],\"stream\":false}" \
  | head -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
echo
sleep 8
docker logs --tail 25 vane 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
