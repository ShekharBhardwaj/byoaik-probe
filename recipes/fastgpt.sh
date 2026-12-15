#!/usr/bin/env bash
# FastGPT v4.18.1, started from the project's published Docker images with
# plain "docker run", following its own compose file (deploy/version/main,
# pgvector variant). Eight containers: MongoDB, Redis, RustFS (file storage),
# Postgres with pgvector, the plugin service, the FastGPT app, AI Proxy and
# AI Proxy's own Postgres. The code sandbox and agent sandbox services are
# left out, the app starts without them.
# The key is given the way a user would: sign in as root, add an OpenAI
# "channel" with the key on the model page, then press that page's "test
# model" button for gpt-4o-mini. FastGPT does not call the provider itself:
# the app sends the test chat to the AI Proxy container, and AI Proxy sends
# it to api.openai.com with the key. So AI Proxy is the container that gets
# the probe certificate.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
D="$HOME/fastgpt"; mkdir -p "$D"
R=public.ecr.aws/docker/library
N=(--network "$PROBE_NET")

# MongoDB has to run as a one-member replica set with a key file. This is the
# start script from the compose file, written to a file instead of inline.
cat > "$D/mongo-start.sh" <<'MONGO'
openssl rand -base64 128 > /data/mongodb.key
chmod 400 /data/mongodb.key
chown 999:999 /data/mongodb.key
echo 'try { rs.status(); } catch (error) {
  if (error.code !== 94) throw error;
  rs.initiate({ _id: "rs0", members: [{ _id: 0, host: "fastgpt-mongo:27017" }] });
}' > /data/initReplicaSet.js
docker-entrypoint.sh mongod --keyFile /data/mongodb.key --replSet rs0 &
pid=$!
until mongosh --quiet -u myusername -p mypassword --authenticationDatabase admin /data/initReplicaSet.js; do
  kill -0 "$pid" 2>/dev/null || exit 1
  echo "Waiting for MongoDB replica set initialization..."
  sleep 2
done
wait "$pid"
MONGO

# Settings shared by the app and the plugin service (database and storage).
cat > "$D/shared.env" <<'ENV'
MONGODB_URI=mongodb://myusername:mypassword@fastgpt-mongo:27017/fastgpt?authSource=admin
REDIS_URL=redis://default:mypassword@fastgpt-redis:6379
STORAGE_VENDOR=minio
STORAGE_REGION=us-east-1
STORAGE_ACCESS_KEY_ID=rustfsadmin
STORAGE_SECRET_ACCESS_KEY=rustfsadmin
STORAGE_PUBLIC_BUCKET=fastgpt-public
STORAGE_PRIVATE_BUCKET=fastgpt-private
STORAGE_S3_ENDPOINT=http://fastgpt-rustfs:9000
STORAGE_S3_FORCE_PATH_STYLE=true
STORAGE_S3_MAX_RETRIES=3
LOG_ENABLE_CONSOLE=true
LOG_CONSOLE_LEVEL=info
LOG_ENABLE_OTEL=false
ENV

# Databases and storage first.
docker run -d --name fastgpt-mongo "${N[@]}" \
  -e MONGO_INITDB_ROOT_USERNAME=myusername -e MONGO_INITDB_ROOT_PASSWORD=mypassword \
  -v "$D/mongo-start.sh:/mongo-start.sh:ro" --entrypoint bash \
  "$R/mongo:8.3.17" /mongo-start.sh > /dev/null
docker run -d --name fastgpt-redis "${N[@]}" "$R/redis:7.2-alpine" \
  redis-server --requirepass mypassword --loglevel warning --maxclients 10000 \
  --appendonly yes --save 60 10 --maxmemory 1gb --maxmemory-policy noeviction > /dev/null
# The file storage makes a version check of its own, so it gets the certificate too.
docker run -d --name fastgpt-rustfs "${N[@]}" -v fastgpt-rustfs:/data \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt \
  -e RUSTFS_ACCESS_KEY=rustfsadmin -e RUSTFS_SECRET_KEY=rustfsadmin -e RUSTFS_VOLUMES=/data \
  -e RUSTFS_ADDRESS=:9000 -e RUSTFS_CONSOLE_ADDRESS=:9001 -e RUSTFS_CONSOLE_ENABLE=true \
  -e RUSTFS_OBS_LOGGER_LEVEL=error -e RUSTFS_OBS_LOG_DIRECTORY=/logs \
  ghcr.io/rustfs/rustfs:1.0.4 > /dev/null
# The app looks for the vector database under the name fastgpt-vector.
docker run -d --name fastgpt-vector "${N[@]}" \
  -e POSTGRES_USER=username -e POSTGRES_PASSWORD=password -e POSTGRES_DB=postgres \
  ghcr.io/labring/fastgpt-pg:0.8.7-pg18 > /dev/null
docker run -d --name fastgpt-aiproxy-pg "${N[@]}" \
  -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=aiproxy -e POSTGRES_DB=aiproxy \
  "$R/postgres:18.7" > /dev/null

# Wait for each one with the same check the compose file uses.
for _ in $(seq 1 60); do
  docker exec fastgpt-mongo mongosh --quiet -u myusername -p mypassword --authenticationDatabase admin \
    --eval 'quit(db.hello().isWritablePrimary ? 0 : 1)' > /dev/null 2>&1 && break; sleep 3; done
for _ in $(seq 1 40); do docker exec fastgpt-vector pg_isready -U username -d postgres > /dev/null 2>&1 && break; sleep 3; done
for _ in $(seq 1 40); do docker exec fastgpt-aiproxy-pg pg_isready -U postgres -d aiproxy > /dev/null 2>&1 && break; sleep 3; done
for _ in $(seq 1 40); do docker exec fastgpt-rustfs curl -fsS -o /dev/null http://127.0.0.1:9000/health 2> /dev/null && break; sleep 3; done
echo "databases: started"

# AI Proxy is the container that talks to the model provider. It is a Go
# program, so it gets the probe certificate as its system bundle.
docker run -d --name fastgpt-aiproxy "${N[@]}" --restart unless-stopped \
  -e ADMIN_KEY=token -e LOG_DETAIL_STORAGE_HOURS=1 \
  -e SQL_DSN=postgres://postgres:aiproxy@fastgpt-aiproxy-pg:5432/aiproxy \
  -e RETRY_TIMES=3 -e BILLING_ENABLED=false -e DISABLE_MODEL_CONFIG=true \
  -v "$PROBE_CA:/probe-ca.crt:ro" -v "$PROBE_CA:/etc/ssl/certs/ca-certificates.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt \
  ghcr.io/labring/aiproxy:v0.8.1 > /dev/null

# The plugin service. The app refuses to finish starting without it.
docker run -d --name fastgpt-plugin "${N[@]}" --restart always --env-file "$D/shared.env" \
  -e MONGODB_URI='mongodb://myusername:mypassword@fastgpt-mongo:27017/fastgpt-plugin?authSource=admin' \
  -e MONGO_MAX_LINK=100 -e AUTH_TOKEN=fastgpt_plugin_auth_token_32char \
  -e FASTGPT_BASE_URL=http://fastgpt-app:3000 -e SERVICE_REQUEST_MAX_CONTENT_LENGTH=10 -e MAX_API_SIZE=10 \
  -e LOG_OTEL_SERVICE_NAME=fastgpt-plugin \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt \
  ghcr.io/labring/fastgpt-plugin:v1.3.1 > /dev/null
for _ in $(seq 1 60); do docker exec fastgpt-plugin curl -sf -o /dev/null http://localhost:3000/health 2> /dev/null && break; sleep 3; done
for _ in $(seq 1 40); do docker exec fastgpt-aiproxy curl -sf -o /dev/null http://localhost:3000/api/status 2> /dev/null && break; sleep 3; done
echo "plugin and aiproxy: started"

# The FastGPT app itself. It only talks to AI Proxy for model calls, the
# certificate is given to it as well in case it fetches anything on its own.
docker run -d --name fastgpt-app "${N[@]}" --restart always -p 127.0.0.1:3000:3000 --env-file "$D/shared.env" \
  -e PG_URL=postgresql://username:password@fastgpt-vector:5432/postgres \
  -e HOSTNAME=0.0.0.0 -e DB_MAX_LINK=20 -e ROOT_KEY=fastgpt-xxx -e FILE_TOKEN_KEY=filetokenkey \
  -e AES256_SECRET_KEY=fastgptsecret -e INVOKE_TOKEN_SECRET=fastgpt_invoke_token_secret_32_chars_min \
  -e PLUGIN_BASE_URL=http://fastgpt-plugin:3000 -e PLUGIN_TOKEN=fastgpt_plugin_auth_token_32char \
  -e AIPROXY_API_ENDPOINT=http://fastgpt-aiproxy:3000 -e AIPROXY_API_TOKEN=token \
  -e TRUSTED_PROXY_ENABLE=false -e LOG_OTEL_SERVICE_NAME=fastgpt-client \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt \
  ghcr.io/labring/fastgpt:v4.18.1 > /dev/null

B=http://127.0.0.1:3000/api
H='Content-Type: application/json'
# First start creates the database collections and the root user, so allow up
# to 8 minutes. getInitData is an API route that needs no sign-in.
for _ in $(seq 1 160); do curl -sf -o /dev/null -m 5 "$B/common/system/getInitData" && break; sleep 3; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 10 "$B/common/system/getInitData" || echo "server did not answer"

# Sign in as root. The first-run password is fixed at 123456. The sign-in page
# first asks for a short one-time code, then sends the SHA-256 of the password
# together with that code. Retried a few times, slowly, because the root user
# may be created a little after the API starts answering.
PSW="$(printf '%s' 123456 | sha256sum | cut -d' ' -f1)"
TOKEN=""
for i in 1 2 3 4 5 6; do
  CODE="$(curl -sS -m 20 "$B/support/user/account/preLogin?username=root" | python3 -c 'import json,sys
try: print((lambda d: (d.get("data") or d).get("code",""))(json.load(sys.stdin)))
except Exception: print("")')"
  TOKEN="$(curl -sS -m 30 "$B/support/user/account/loginByPassword" -H "$H" \
    -d "{\"username\":\"root\",\"password\":\"$PSW\",\"code\":\"$CODE\"}" | python3 -c 'import json,sys
try:
    d=json.load(sys.stdin)
    print((d.get("data") or d).get("token",""))
    print("login code:", d.get("code"), str(d.get("message"))[:120], file=sys.stderr)
except Exception as e: print(""); print("login parse failed", e, file=sys.stderr)')"
  [ -n "$TOKEN" ] && break
  echo "sign-in try $i gave no token"; sleep 20
done
[ -n "$TOKEN" ] && echo "signed in" || echo "sign-in gave no token"
# The session token is sent in the "token" header, as the app accepts.
A=(-H "token: $TOKEN")

# Add an OpenAI channel (provider type 1) that holds the key. This is stored
# in AI Proxy.
CH="$(curl -sS -m 60 "${A[@]}" "$B/core/ai/model/channel/create" -H "$H" \
  -d "{\"channelType\":\"system\",\"name\":\"probe-openai\",\"type\":1,\"key\":\"$OPENAI_API_KEY\",\"base_url\":\"https://api.openai.com/v1\",\"models\":[\"gpt-4o-mini\"],\"priority\":1,\"status\":1,\"configs\":{\"chat_upstream_protocol\":\"chat_completions\"}}" \
  | python3 -c 'import json,sys
try:
    d=json.load(sys.stdin)
    print((d.get("data") or d).get("id",""))
    print("create channel code:", d.get("code"), str(d.get("message"))[:160], file=sys.stderr)
except Exception as e: print(""); print("channel parse failed", e, file=sys.stderr)')"
echo "channel: ${CH:-none}"

# The "test model" button for a model that is being added: the app sends a
# short "hi" chat for gpt-4o-mini through that channel. With a made-up key the
# answer is an error, which is expected.
curl -sS -m 120 -w "\ntest model: %{http_code}\n" "${A[@]}" "$B/core/ai/model/test" -H "$H" \
  -d "{\"channelType\":\"system\",\"channelId\":${CH:-0},\"modelData\":{\"type\":\"llm\",\"provider\":\"OpenAI\",\"model\":\"gpt-4o-mini\",\"name\":\"gpt-4o-mini\",\"scope\":\"system\",\"isActive\":true,\"config\":{\"maxContext\":128000,\"maxResponse\":16000,\"quoteMaxToken\":120000,\"maxTemperature\":1.2}}}" \
  | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-400
sleep 8
docker logs --tail 15 fastgpt-aiproxy 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
docker logs --tail 25 fastgpt-app 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
