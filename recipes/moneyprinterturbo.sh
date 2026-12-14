#!/usr/bin/env bash
# MoneyPrinterTurbo, run from its published Docker image the way its
# docker-compose.release.yml runs the "api" service (python3 main.py, port 8080).
# The key is given the documented way, in config.toml: the example config is
# copied out of the image and three lines in its [app] section are set
# (llm_provider, openai_api_key, openai_model_name). Then the script endpoint
# is called once. It only asks the model for a video script; no video is made.
# The app tries the model up to 5 times and then answers 503, which is expected
# with a made-up key.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
IMG=ghcr.io/harry0703/moneyprinterturbo:latest
D="$HOME/mpt-data"; mkdir -p "$D/storage"; chmod -R 777 "$D"
docker run --rm --entrypoint cat "$IMG" /MoneyPrinterTurbo/config.example.toml > "$D/config.toml"
sed -i.bak \
  -e 's|^llm_provider = .*|llm_provider = "openai"|' \
  -e "s|^openai_api_key = .*|openai_api_key = \"$OPENAI_API_KEY\"|" \
  -e 's|^openai_model_name = .*|openai_model_name = "gpt-4o-mini"|' \
  "$D/config.toml"
rm -f "$D/config.toml.bak"; chmod 666 "$D/config.toml"
echo "config lines set: $(grep -c -E '^(llm_provider = "openai"|openai_api_key = "sk-|openai_model_name = "gpt-4o-mini")' "$D/config.toml") of 3"
docker run -d --name mpt --network "$PROBE_NET" -p 127.0.0.1:8080:8080 \
  -v "$D/config.toml:/MoneyPrinterTurbo/config.toml" -v "$D/storage:/MoneyPrinterTurbo/storage" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  "$IMG" python3 main.py > /dev/null
B=http://127.0.0.1:8080
for _ in $(seq 1 90); do curl -sf -o /dev/null -m 5 "$B/ping" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/ping" || { docker logs --tail 40 mpt 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"; exit 1; }
curl -sS -m 120 -w "\nscript: %{http_code}\n" "$B/api/v1/scripts" -H 'Content-Type: application/json' \
  -d '{"video_subject":"Spring flowers","video_language":"en","paragraph_number":1}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 8
docker logs --tail 25 mpt 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
