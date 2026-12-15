#!/usr/bin/env bash
# RAGFlow, run from its published Docker image (infiniflow/ragflow:v1.1.0, the
# small image with no embedding models inside) together with the five services
# its own compose file starts next to it: MySQL, the MinIO-compatible object
# store, Kvrocks, NATS and a document engine. Infinity is used as the document
# engine (DOC_ENGINE=infinity) because it is the lightest one the project
# supports. The compose file is translated by hand into plain docker run calls;
# image tags, passwords and settings are the defaults from docker/.env and
# docker/docker-compose-base.yml at the v1.1.0 tag.
# The key is given the way a user would: through the HTTP calls the model
# settings page makes. A new account is registered, then the key is sent to
# the "check connection" call for the OpenAI provider, which makes RAGFlow send
# one short chat request to the provider. After that the provider and the key
# are saved as an instance and one question is sent through the saved model.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
PW=infini_rag_flow
W="$HOME/ragflow-probe"; mkdir -p "$W"

# Infinity reads its settings from a file. This is the project's own
# docker/infinity_conf.toml with a smaller memory ceiling.
cat > "$W/infinity_conf.toml" <<'TOML'
[general]
version                  = "0.7.5"
time_zone                = "utc-8"

[network]
server_address           = "0.0.0.0"
postgres_port            = 5432
http_port                = 23820
client_port              = 23817
connection_pool_size     = 128

[log]
log_filename             = "infinity.log"
log_dir                  = "/var/infinity/log"
log_to_stdout            = true
log_file_max_size        = "100MB"
log_file_rotate_count    = 10
log_level                = "info"

[storage]
persistence_dir          = "/var/infinity/persistence"
data_dir                 = "/var/infinity/data"
optimize_interval        = "10s"
cleanup_interval         = "60s"
compact_interval         = "120s"
storage_type             = "local"
mem_index_capacity       = 65536

[buffer]
buffer_manager_size      = "2GB"
lru_num                  = 7
temp_dir                 = "/var/infinity/tmp"
result_cache             = "off"
memindex_memory_quota    = "1GB"

[wal]
wal_dir                  = "/var/infinity/wal"

[resource]
TOML
chmod 644 "$W/infinity_conf.toml"

# The five services. None of them talks to the model provider, so none needs
# the certificate bundle.
docker run -d --name mysql --network "$PROBE_NET" --ulimit nofile=65536:65536 \
  -e MYSQL_ROOT_PASSWORD="$PW" -e MYSQL_DATABASE=rag_flow \
  mysql:8.0.40 --max_connections=1000 --character-set-server=utf8mb4 \
  --collation-server=utf8mb4_unicode_ci --default-authentication-plugin=mysql_native_password \
  --tls_version=TLSv1.2,TLSv1.3 --binlog_expire_logs_seconds=604800 > /dev/null
docker run -d --name minio --network "$PROBE_NET" --ulimit nofile=65536:65536 \
  -e MINIO_ROOT_USER=rag_flow -e MINIO_ROOT_PASSWORD="$PW" \
  pgsty/silo:RELEASE.2026-08-06T00-00-00Z server --console-address :9001 /data > /dev/null
# Kvrocks takes its password from a settings file, which the project writes in
# a small start script (docker/kvrocks-entrypoint.sh). The same lines are run here.
docker run -d --name kvrocks --network "$PROBE_NET" --user 0:0 --ulimit nofile=65536:65536 \
  -e REDIS_PASSWORD="$PW" --entrypoint /bin/sh apache/kvrocks:2.16.0 -c \
  'mkdir -p /var/lib/kvrocks && { echo "bind 0.0.0.0"; echo "port 6379"; echo "dir /var/lib/kvrocks"; printf "requirepass %s\n" "$REDIS_PASSWORD"; } > /var/lib/kvrocks/kvrocks.conf && exec kvrocks -c /var/lib/kvrocks/kvrocks.conf --dir /var/lib/kvrocks' > /dev/null
docker run -d --name nats --network "$PROBE_NET" --ulimit nofile=65536:65536 \
  nats:2.14.2 -js -sd /data --http_port 8222 > /dev/null
docker run -d --name infinity --network "$PROBE_NET" --ulimit nofile=500000:500000 \
  -v "$W/infinity_conf.toml:/infinity_conf.toml:ro" \
  infiniflow/infinity:v0.7.5-x64-v3 -f /infinity_conf.toml > /dev/null

# RAGFlow stops if a service is missing when it starts, so wait for each one.
# These are the same checks the compose file uses as health checks. MySQL is
# asked over TCP because its first start runs a short setup phase that only
# listens on a local socket.
for _ in $(seq 1 90); do docker exec mysql mysqladmin ping -h 127.0.0.1 --protocol=tcp -uroot -p"$PW" > /dev/null 2>&1 && break; sleep 2; done
docker exec mysql mysqladmin ping -h 127.0.0.1 --protocol=tcp -uroot -p"$PW" 2> /dev/null | sed 's/^/mysql: /' || echo "mysql: not ready"
for _ in $(seq 1 60); do docker exec minio curl -sf -o /dev/null http://localhost:9000/minio/health/live && break; sleep 2; done
docker exec minio curl -s -o /dev/null -w "minio: %{http_code}\n" http://localhost:9000/minio/health/live || echo "minio: not ready"
for _ in $(seq 1 60); do docker exec kvrocks redis-cli -a "$PW" ping 2> /dev/null | grep -q PONG && break; sleep 2; done
echo "kvrocks: $(docker exec kvrocks redis-cli -a "$PW" ping 2> /dev/null || echo not ready)"
for _ in $(seq 1 90); do docker exec infinity curl -s -o /dev/null -m 5 http://localhost:23820/admin/node/current && break; sleep 2; done
docker exec infinity curl -s -o /dev/null -m 5 -w "infinity: %{http_code}\n" http://localhost:23820/admin/node/current || echo "infinity: not ready"
echo "nats: $(docker inspect -f '{{.State.Status}}' nats 2> /dev/null)"

# RAGFlow itself: one Go program that runs the admin server, the API server
# and the workers, plus nginx for the web page. With no arguments it starts
# everything, as the compose file does. The settings below are the lines from
# docker/.env that its settings template reads. It is restarted if it stops
# during start-up, as the compose file also asks for.
docker run -d --name ragflow --network "$PROBE_NET" -p 127.0.0.1:9380:9380 \
  --ulimit nofile=65535:65535 --restart on-failure:5 \
  -e DOC_ENGINE=infinity -e DB_TYPE=mysql -e DEVICE=cpu \
  -e MYSQL_HOST=mysql -e MYSQL_PASSWORD="$PW" -e MYSQL_DBNAME=rag_flow -e MYSQL_MAX_PACKET=1073741824 \
  -e MINIO_HOST=minio -e MINIO_USER=rag_flow -e MINIO_PASSWORD="$PW" \
  -e KVROCKS_HOST=kvrocks -e KVROCKS_PORT=6379 -e REDIS_PASSWORD="$PW" \
  -e NATS_HOST=nats -e INFINITY_HOST=infinity -e TEI_HOST=tei \
  -e REGISTER_ENABLED=1 -e ENABLE_REGISTER=1 -e DISABLE_PASSWORD_LOGIN=false \
  -e ADMIN_DEFAULT_PASSWORD=admin -e ALLOW_ANY_HOST=0 -e USE_DOCLING=false \
  -e DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1 -e THREAD_POOL_MAX_WORKERS=128 -e TZ=UTC \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" \
  -e SSL_CERT_FILE=/probe-ca.crt \
  infiniflow/ragflow:v1.1.0 > /dev/null

B=http://127.0.0.1:9380/api/v1
H='Content-Type: application/json'
# First start creates the database tables. The ping route is an API route that
# needs no sign-in, so it tells us the API server is up. Allow up to 8 minutes.
for _ in $(seq 1 160); do curl -sf -o /dev/null -m 5 "$B/system/ping" && break; sleep 3; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 10 "$B/system/ping" || echo "server did not answer"

# Register an account. The answer carries the sign-in token in its
# Authorization header, the same one the web page keeps after sign-up.
# The password is a throwaway made up for this run.
curl -sS -m 30 -D "$W/register.headers" -o "$W/register.json" -w "register: %{http_code}\n" \
  "$B/users" -H "$H" -d '{"email":"probe@example.com","nickname":"probe","password":"probe-Password-1!"}'
head -c 200 "$W/register.json" 2> /dev/null; echo
TOKEN="$(tr -d '\r' < "$W/register.headers" 2> /dev/null | awk 'tolower($1)=="authorization:"{print $2; exit}')"
[ -n "$TOKEN" ] && echo "signed in" || echo "register gave no token"
A=(-H "Authorization: $TOKEN")

# Signed-in routes answer 503 until the API server has heard from the admin
# server inside the same container, which takes a few seconds.
for _ in $(seq 1 40); do
  S="$(curl -s -o /dev/null -w '%{http_code}' -m 10 "${A[@]}" "$B/users/me")"
  [ "$S" = "200" ] && break; sleep 3
done
echo "profile: $S"

# Check the key for the OpenAI provider, as the "add model" form does before
# saving. RAGFlow sends one short chat request to the provider with the key.
# With a made-up key the provider refuses, so the answer here is an error,
# which is expected.
curl -sS -m 120 -w "\ncheck connection: %{http_code}\n" "${A[@]}" "$B/providers/OpenAI/connection" -H "$H" \
  -d "{\"api_key\":\"$OPENAI_API_KEY\",\"model_info\":[{\"model_name\":\"gpt-4o-mini\",\"model_type\":[\"chat\"],\"max_tokens\":128000}]}" \
  | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-400

# Then save it the way the form does: add the provider, save the key as an
# instance with one chat model, and ask that model one question.
curl -sS -m 30 -X PUT -w "\nadd provider: %{http_code}\n" "${A[@]}" "$B/providers" -H "$H" \
  -d '{"provider_name":"OpenAI"}' | cut -c1-200
curl -sS -m 60 -w "\nsave key: %{http_code}\n" "${A[@]}" "$B/providers/OpenAI/instances" -H "$H" \
  -d "{\"instance_name\":\"probe\",\"api_key\":\"$OPENAI_API_KEY\",\"model_info\":[{\"model_name\":\"gpt-4o-mini\",\"model_type\":[\"chat\"],\"max_tokens\":128000}]}" \
  | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-200
curl -sS -m 120 -w "\nchat: %{http_code}\n" "${A[@]}" "$B/chat/to-model" -H "$H" \
  -d '{"provider_name":"OpenAI","instance_name":"probe","model_name":"gpt-4o-mini","question":"Say hi","stream":false}' \
  | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-400
sleep 8
docker logs --tail 30 ragflow 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
