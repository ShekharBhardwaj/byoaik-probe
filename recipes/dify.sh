#!/usr/bin/env bash
# Dify 1.21.0, run from its published Docker images. The project's compose file
# (docker/docker-compose.yaml) is translated by hand and cut down to the four
# services needed to reach one model call: Postgres, Redis, the API server and
# the plugin daemon. Left out: the web page, nginx, the Celery workers, the
# code sandbox, the SSRF proxy, the agent backend and the vector store. None of
# them takes part in saving a model provider key.
# In this version OpenAI support is not built in. It is a plugin that the API
# server downloads from marketplace.dify.ai and the plugin daemon installs
# (its Python packages come from PyPI). So this run also shows those downloads.
# The key is given the way a user would: first-run setup, sign in, install the
# OpenAI plugin from the marketplace, then save the key on the model provider
# page. Saving makes Dify check the key by sending one short gpt-4o-mini
# request to the provider. That request is sent by the plugin's Python process
# inside the plugin daemon container, so that container needs the certificate.
# The API server needs it too, for the marketplace download.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
V=1.21.0
DBPASS=difyai123456
# Default shared secrets from docker/envs/core-services/*.defaults.
DAEMON_KEY='lYkiYYT6owG+71oLerGzA7GXCgOT++6ovaezWAjpCjf+Sjc3ZtU+qUEi'
INNER_KEY='QaHbTe77CtuXmsfyhR7+vRjI/+XbV1AaFy691iy+kGDv2Jvy0/eAh8Y1'

docker run -d --name dify-db --network "$PROBE_NET" \
  -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD="$DBPASS" -e POSTGRES_DB=dify \
  -e PGDATA=/var/lib/postgresql/data/pgdata \
  postgres:15-alpine > /dev/null
docker run -d --name dify-redis --network "$PROBE_NET" \
  redis:6-alpine redis-server --requirepass "$DBPASS" > /dev/null
for _ in $(seq 1 60); do docker exec dify-db pg_isready -U postgres -d dify > /dev/null 2>&1 && break; sleep 2; done
sleep 3

# Plugin daemon (Go, runs each plugin as a Python process). It makes its own
# database (dify_plugin) on first start. It hands SSL_CERT_FILE and
# REQUESTS_CA_BUNDLE on to the package installer and to the plugin process.
docker run -d --name dify-plugin-daemon --network "$PROBE_NET" \
  -e DB_HOST=dify-db -e DB_PORT=5432 -e DB_USERNAME=postgres -e DB_PASSWORD="$DBPASS" \
  -e DB_DATABASE=dify_plugin -e DB_SSL_MODE=disable \
  -e REDIS_HOST=dify-redis -e REDIS_PORT=6379 -e REDIS_PASSWORD="$DBPASS" \
  -e SERVER_PORT=5002 -e SERVER_KEY="$DAEMON_KEY" \
  -e DIFY_INNER_API_URL=http://dify-api:5001 -e DIFY_INNER_API_KEY="$INNER_KEY" \
  -e PLUGIN_STORAGE_TYPE=local -e PLUGIN_STORAGE_LOCAL_ROOT=/app/storage \
  -e PLUGIN_WORKING_PATH=/app/storage/cwd -e PLUGIN_INSTALLED_PATH=plugin \
  -e PLUGIN_PACKAGE_CACHE_PATH=plugin_packages -e PLUGIN_MEDIA_CACHE_PATH=assets \
  -e FORCE_VERIFYING_SIGNATURE=true -e PYTHON_ENV_INIT_TIMEOUT=120 \
  -e PLUGIN_MAX_EXECUTION_TIMEOUT=600 -e MAX_PLUGIN_PACKAGE_SIZE=52428800 \
  -e PLUGIN_REMOTE_INSTALLING_HOST=0.0.0.0 -e PLUGIN_REMOTE_INSTALLING_PORT=5003 \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" \
  -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  langgenius/dify-plugin-daemon:0.6.17-local > /dev/null

# API server (Python). MODE=api, and it runs the database migrations first.
docker run -d --name dify-api --network "$PROBE_NET" -p 127.0.0.1:5001:5001 \
  -e MODE=api -e MIGRATION_ENABLED=true -e SECRET_KEY=probe-secret-key-not-for-real-use \
  -e DB_HOST=dify-db -e DB_PORT=5432 -e DB_USERNAME=postgres -e DB_PASSWORD="$DBPASS" -e DB_DATABASE=dify \
  -e REDIS_HOST=dify-redis -e REDIS_PORT=6379 -e REDIS_PASSWORD="$DBPASS" \
  -e CELERY_BROKER_URL="redis://:$DBPASS@dify-redis:6379/1" \
  -e PLUGIN_DAEMON_URL=http://dify-plugin-daemon:5002 -e PLUGIN_DAEMON_KEY="$DAEMON_KEY" \
  -e INNER_API_KEY_FOR_PLUGIN="$INNER_KEY" \
  -e SERVER_WORKER_CLASS=gevent -e GUNICORN_TIMEOUT=360 \
  -e OPENDAL_FS_ROOT=storage -e CONSOLE_CORS_ALLOW_ORIGINS='*' \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" \
  -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  "langgenius/dify-api:$V" > /dev/null

B=http://127.0.0.1:5001/console/api
H='Content-Type: application/json'
J="$HOME/dify.cookies"
redact() { sed "s/$OPENAI_API_KEY/<test key>/g"; }

# First start runs a long list of database migrations. The setup status route
# is an API route that needs no sign-in and reads the database.
for _ in $(seq 1 120); do curl -sf -o /dev/null -m 5 "$B/setup" && break; sleep 3; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 10 "$B/setup" || echo "server did not answer"

# First-run setup: make the admin account. Then sign in. The sign-in route
# expects the password Base64 encoded, as the web page sends it.
PW='probe-Password-1'
curl -sS -m 60 -w "\nsetup: %{http_code}\n" "$B/setup" -H "$H" \
  -d "{\"email\":\"probe@example.com\",\"name\":\"probe\",\"password\":\"$PW\"}" | cut -c1-200
PW64="$(printf '%s' "$PW" | base64)"
curl -sS -m 60 -c "$J" -w "\nlogin: %{http_code}\n" "$B/login" -H "$H" \
  -d "{\"email\":\"probe@example.com\",\"password\":\"$PW64\",\"remember_me\":true}" | cut -c1-200
# Sign-in sets cookies. Every later call must repeat the csrf_token cookie in
# the X-CSRF-Token header.
CSRF="$(awk '$6=="csrf_token"{print $7}' "$J" 2>/dev/null | tail -1)"
[ -n "$CSRF" ] && echo "signed in" || echo "sign-in gave no csrf cookie"
A=(-b "$J" -H "X-CSRF-Token: $CSRF")
W="$B/workspaces/current"

# Ask Dify for the newest OpenAI plugin package (it asks the marketplace).
UID_="$(curl -sS -m 60 "${A[@]}" "$W/plugin/list/latest-versions" -H "$H" -d '{"plugin_ids":["langgenius/openai"]}' \
  | python3 -c 'import json,sys
try:
    v=(json.load(sys.stdin).get("versions") or {}).get("langgenius/openai") or {}
    print(v.get("unique_identifier",""))
except Exception as e: print(""); print("latest-versions parse failed", e, file=sys.stderr)')"
if [ -z "$UID_" ]; then
  # Fallback: ask the marketplace directly, the same call Dify makes.
  UID_="$(curl -sS -m 30 https://marketplace.dify.ai/api/v1/plugins/batch -H "$H" -d '{"plugin_ids":["langgenius/openai"]}' \
    | python3 -c 'import json,sys
try: print(json.load(sys.stdin)["data"]["plugins"][0]["latest_package_identifier"])
except Exception: print("")')"
fi
echo "plugin package: ${UID_:-none}"

# Install it, as the Install button on the marketplace page does. The API
# server downloads the package and the daemon builds its Python environment.
TASK="$(curl -sS -m 180 "${A[@]}" "$W/plugin/install/marketplace" -H "$H" -d "{\"plugin_unique_identifiers\":[\"$UID_\"]}" \
  | python3 -c 'import json,sys
raw=sys.stdin.read()
try:
    d=json.loads(raw); print(d.get("task_id",""))
    print("install started, all_installed:", d.get("all_installed"), str(d.get("message",""))[:200], file=sys.stderr)
except Exception: print(""); print("install answer:", raw[:300], file=sys.stderr)')"
echo "install task: ${TASK:-none}"

# Wait until the OpenAI provider shows up in the workspace (up to 6 minutes).
READY=no; LAST=
for _ in $(seq 1 72); do
  ST="$(curl -sS -m 20 "${A[@]}" "$W/plugin/tasks/$TASK" | python3 -c 'import json,sys
try:
    t=json.load(sys.stdin).get("task") or {}
    p=(t.get("plugins") or [{}])[0]
    print(t.get("status") or "unknown", "|", str(p.get("message") or "")[:160])
except Exception: print("unknown |")')"
  [ "$ST" = "$LAST" ] || echo "install: $ST"
  LAST="$ST"
  if curl -sS -m 30 "${A[@]}" "$W/model-providers" | python3 -c 'import json,sys
try:
    d=json.load(sys.stdin).get("data") or []
    sys.exit(0 if any("openai" in str(p.get("provider","")) for p in d) else 1)
except Exception: sys.exit(1)'; then READY=yes; break; fi
  case "$ST" in failed*) break ;; esac
  sleep 5
done
echo "openai provider listed: $READY"

# Save the key on the provider, as the "API Key" form on the model provider
# page does. Dify checks the key before saving, by asking the plugin to send
# one short gpt-4o-mini request. This is the call that sends the key. With a
# made-up key the provider refuses and Dify answers with an error (400).
for TRY in 1 2; do
  CODE="$(curl -sS -m 180 -o "$HOME/dify.save.out" -w "%{http_code}" "${A[@]}" \
    "$W/model-providers/langgenius/openai/openai/credentials" -H "$H" \
    -d "{\"credentials\":{\"openai_api_key\":\"$OPENAI_API_KEY\"},\"name\":\"probe\"}")"
  echo "save key (try $TRY): $CODE"
  redact < "$HOME/dify.save.out" | cut -c1-400; echo
  # 5xx or no answer means the plugin was not running yet: wait and try once more.
  case "$CODE" in 5*|000) sleep 20 ;; *) break ;; esac
done
sleep 8
echo "--- api log"
docker logs --tail 25 dify-api 2>&1 | redact | cut -c1-220
echo "--- plugin daemon log"
docker logs --tail 40 dify-plugin-daemon 2>&1 | redact | cut -c1-220
exit 0
