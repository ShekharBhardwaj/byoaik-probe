#!/usr/bin/env bash
# Langfuse, run from its published Docker image (langfuse/langfuse, tag 4, the
# web app) with the databases its docker-compose.yml starts next to it:
# Postgres, ClickHouse, Redis and MinIO. The background worker is left out: it
# handles trace ingest and scheduled evaluations, and the playground call used
# here is answered by the web app alone.
# First-run setup is done the documented headless way, with the
# LANGFUSE_INIT_* environment variables: they create an organisation, a
# project, a pair of project API keys and one user at start.
# The key is given the way a user would, through the app's own public API:
# PUT /api/public/llm-connections stores an OpenAI connection for the project
# (the same thing the "LLM Connections" settings page does). Then the script
# signs in as the init user and sends one message through the playground's
# own route, /api/chatCompletion, which makes Langfuse call the provider with
# the stored key.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
IMG=langfuse/langfuse:4
PK=pk-lf-probe-0000-public
SK=sk-lf-probe-0000-secret
EMAIL=probe-admin@example.com
PASS=probe-Password-1

docker run -d --name postgres --network "$PROBE_NET" \
  -e POSTGRES_USER=postgres -e POSTGRES_PASSWORD=postgres -e POSTGRES_DB=postgres -e TZ=UTC -e PGTZ=UTC \
  postgres:17 > /dev/null
docker run -d --name redis --network "$PROBE_NET" redis:7 \
  --requirepass myredissecret --maxmemory-policy noeviction > /dev/null
docker run -d --name clickhouse --network "$PROBE_NET" --ulimit nofile=262144:262144 \
  -e CLICKHOUSE_DB=default -e CLICKHOUSE_USER=clickhouse -e CLICKHOUSE_PASSWORD=clickhouse \
  clickhouse/clickhouse-server:26.3.62.3 > /dev/null
# Same start line as the compose file: make the "langfuse" bucket, then serve.
docker run -d --name minio --network "$PROBE_NET" --entrypoint sh \
  -e MINIO_ROOT_USER=minio -e MINIO_ROOT_PASSWORD=miniosecret \
  cgr.dev/chainguard/minio \
  -c 'mkdir -p /data/langfuse && minio server --address ":9000" --console-address ":9001" /data' > /dev/null

# The web app runs its database migrations when it starts and stops if a
# database is not there yet, so wait for both first.
for _ in $(seq 1 60); do docker exec postgres pg_isready -U postgres > /dev/null 2>&1 && break; sleep 2; done
for _ in $(seq 1 90); do
  docker exec clickhouse wget -q -O /dev/null http://localhost:8123/ping > /dev/null 2>&1 && break; sleep 2
done
for _ in $(seq 1 30); do docker exec redis redis-cli -a myredissecret ping 2> /dev/null | grep -q PONG && break; sleep 2; done
sleep 3
echo "databases started"

B=http://127.0.0.1:3000
docker run -d --name langfuse-web --network "$PROBE_NET" -p 127.0.0.1:3000:3000 \
  -e NEXTAUTH_URL="$B" -e NEXTAUTH_SECRET=mysecret -e SALT=mysalt \
  -e ENCRYPTION_KEY=0000000000000000000000000000000000000000000000000000000000000000 \
  -e DATABASE_URL=postgresql://postgres:postgres@postgres:5432/postgres \
  -e CLICKHOUSE_MIGRATION_URL=clickhouse://clickhouse:9000 -e CLICKHOUSE_URL=http://clickhouse:8123 \
  -e CLICKHOUSE_USER=clickhouse -e CLICKHOUSE_PASSWORD=clickhouse -e CLICKHOUSE_CLUSTER_ENABLED=false \
  -e REDIS_HOST=redis -e REDIS_PORT=6379 -e REDIS_AUTH=myredissecret \
  -e LANGFUSE_S3_EVENT_UPLOAD_BUCKET=langfuse -e LANGFUSE_S3_EVENT_UPLOAD_REGION=auto \
  -e LANGFUSE_S3_EVENT_UPLOAD_ACCESS_KEY_ID=minio -e LANGFUSE_S3_EVENT_UPLOAD_SECRET_ACCESS_KEY=miniosecret \
  -e LANGFUSE_S3_EVENT_UPLOAD_ENDPOINT=http://minio:9000 -e LANGFUSE_S3_EVENT_UPLOAD_FORCE_PATH_STYLE=true \
  -e LANGFUSE_S3_EVENT_UPLOAD_PREFIX=events/ \
  -e LANGFUSE_S3_MEDIA_UPLOAD_BUCKET=langfuse -e LANGFUSE_S3_MEDIA_UPLOAD_REGION=auto \
  -e LANGFUSE_S3_MEDIA_UPLOAD_ACCESS_KEY_ID=minio -e LANGFUSE_S3_MEDIA_UPLOAD_SECRET_ACCESS_KEY=miniosecret \
  -e LANGFUSE_S3_MEDIA_UPLOAD_ENDPOINT=http://minio:9000 -e LANGFUSE_S3_MEDIA_UPLOAD_FORCE_PATH_STYLE=true \
  -e LANGFUSE_S3_MEDIA_UPLOAD_PREFIX=media/ \
  -e LANGFUSE_INIT_ORG_ID=probe-org -e LANGFUSE_INIT_ORG_NAME=Probe \
  -e LANGFUSE_INIT_PROJECT_ID=probe-project -e LANGFUSE_INIT_PROJECT_NAME=Probe \
  -e LANGFUSE_INIT_PROJECT_PUBLIC_KEY="$PK" -e LANGFUSE_INIT_PROJECT_SECRET_KEY="$SK" \
  -e LANGFUSE_INIT_USER_EMAIL="$EMAIL" -e LANGFUSE_INIT_USER_NAME=Probe -e LANGFUSE_INIT_USER_PASSWORD="$PASS" \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt \
  "$IMG" > /dev/null

# First start applies every Postgres and ClickHouse migration, which takes a
# few minutes. /api/public/health with failIfDatabaseUnavailable answers 200
# only once the server is up and can reach Postgres.
H="$B/api/public/health?failIfDatabaseUnavailable=true"
for _ in $(seq 1 240); do
  curl -sf -o /dev/null -m 5 "$H" && break
  [ -n "$(docker ps -q -f name=langfuse-web)" ] || { echo "web container stopped"; break; }
  sleep 2
done
curl -sS -o /dev/null -w "health: %{http_code}\n" -m 10 "$H" || echo "server did not answer the health check"

J="$HOME/langfuse.cookies"; CT='Content-Type: application/json'

# Store the key as an OpenAI connection of the project, signed with the
# project API keys made at start. The first calls can come before the init
# step has written those keys, so retry for a short while.
for _ in $(seq 1 15); do
  C="$(curl -sS -o /dev/null -w '%{http_code}' -m 30 -u "$PK:$SK" -X PUT "$B/api/public/llm-connections" -H "$CT" \
    -d "{\"provider\":\"openai\",\"adapter\":\"openai\",\"secretKey\":\"$OPENAI_API_KEY\"}")"
  case "$C" in 200|201) break ;; esac
  sleep 4
done
echo "save connection: $C"
curl -sS -m 30 -u "$PK:$SK" -w "\nlist connections: %{http_code}\n" "$B/api/public/llm-connections" | cut -c1-400

# Sign in as the init user, the way the sign-in page does (next-auth
# credentials: fetch the CSRF token, then post the form).
CSRF="$(curl -sS -m 30 -c "$J" "$B/api/auth/csrf" | python3 -c 'import json,sys
try: print(json.load(sys.stdin)["csrfToken"])
except Exception: print("")')"
curl -sS -o /dev/null -w "sign in: %{http_code}\n" -m 60 -b "$J" -c "$J" "$B/api/auth/callback/credentials" \
  --data-urlencode "csrfToken=$CSRF" --data-urlencode "email=$EMAIL" --data-urlencode "password=$PASS" \
  --data-urlencode "callbackUrl=$B/" --data-urlencode "json=true"
curl -sS -m 30 -b "$J" "$B/api/auth/session" | python3 -c 'import json,sys
try: print("session user:", (json.load(sys.stdin).get("user") or {}).get("email", "none"))
except Exception as e: print("session parse failed", e)'

# One playground message. The web app reads the stored key and calls the
# provider itself. A wrong key makes the provider answer 401, and the app
# passes that status on here.
curl -sS -m 150 -b "$J" -w "\nchat: %{http_code}\n" "$B/api/chatCompletion" -H "$CT" \
  -d '{"projectId":"probe-project","streaming":false,"messages":[{"type":"user","role":"user","content":"Say hi"}],"modelParams":{"provider":"openai","adapter":"openai","model":"gpt-4o-mini","max_tokens":16}}' \
  | sed "s/$OPENAI_API_KEY/<test key>/g" | tail -c 600
echo
sleep 8
docker logs --tail 30 langfuse-web 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-300
exit 0
