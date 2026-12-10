#!/usr/bin/env bash
# LobeChat (now published as LobeHub), run from its Docker image with the
# Postgres database its instructions call for, and driven through the HTTP
# calls its web page makes: register, save an OpenAI key in the provider
# settings, send one chat message.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name lobe-postgres --network "$PROBE_NET" -e POSTGRES_PASSWORD=probe-pg-password \
  paradedb/paradedb:latest-pg17 -c shared_preload_libraries=pg_search,pg_cron,pg_stat_statements > /dev/null
for _ in $(seq 1 60); do docker exec lobe-postgres pg_isready -U postgres -h 127.0.0.1 > /dev/null 2>&1 && break; sleep 2; done
docker exec lobe-postgres pg_isready -U postgres -h 127.0.0.1 > /dev/null 2>&1 || { echo "database did not start"; docker ps -a --format '{{.Names}} {{.Status}}'; docker logs --tail 40 lobe-postgres 2>&1 | cut -c1-220; exit 1; }
sleep 5
JWKS="$(node -e 'const k=require("crypto").generateKeyPairSync("rsa",{modulusLength:2048}).privateKey.export({format:"jwk"});console.log(JSON.stringify({keys:[{...k,use:"sig",kid:"probe",alg:"RS256"}]}))')"
docker run -d --name lobehub --network "$PROBE_NET" -p 127.0.0.1:3210:3210 \
  -e APP_URL=http://localhost:3210 -e INTERNAL_APP_URL=http://localhost:3210 \
  -e KEY_VAULTS_SECRET="$(openssl rand -base64 32)" -e AUTH_SECRET="$(openssl rand -base64 32)" -e JWKS_KEY="$JWKS" \
  -e DATABASE_URL=postgres://postgres:probe-pg-password@lobe-postgres:5432/postgres \
  -e S3_ACCESS_KEY_ID=unused -e S3_SECRET_ACCESS_KEY=unused -e S3_ENDPOINT=http://localhost:9000 -e S3_BUCKET=lobe \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e NODE_EXTRA_CA_CERTS=/probe-ca.crt -e SSL_CERT_FILE=/probe-ca.crt \
  lobehub/lobehub > /dev/null
B=http://localhost:3210
for _ in $(seq 1 120); do curl -sf -o /dev/null -m 5 "$B/api/auth/ok" && break; sleep 2; done
curl -sf -o /dev/null -m 5 "$B/api/auth/ok" || { echo "server did not start"; docker logs --tail 60 lobehub 2>&1 | cut -c1-220; exit 1; }
J='Content-Type: application/json'; O="Origin: $B"; C="$HOME/work/lobe-cookies.txt"
curl -sS -o /dev/null -w "register: %{http_code}\n" -c "$C" "$B/api/auth/sign-up/email" -H "$J" -H "$O" \
  -d '{"name":"Probe","email":"probe@example.com","password":"probe-Password-1"}'
curl -sS -o /dev/null -w "sign in: %{http_code}\n" -b "$C" -c "$C" "$B/api/auth/sign-in/email" -H "$J" -H "$O" \
  -d '{"email":"probe@example.com","password":"probe-Password-1"}'
BODY="$(python3 -c 'import json,os; print(json.dumps({"json":{"id":"openai","value":{"keyVaults":{"apiKey":os.environ["OPENAI_API_KEY"]}}}}))')"
curl -sS -w "\nsave key: %{http_code}\n" -b "$C" "$B/trpc/lambda/aiProvider.updateAiProviderConfig" -H "$J" -H "$O" -d "$BODY" | tail -c 300
curl -sS -m 90 -w "\nchat: %{http_code}\n" -b "$C" "$B/webapi/chat/openai" -H "$J" -H "$O" \
  -d '{"model":"gpt-4o-mini","stream":true,"messages":[{"role":"user","content":"Say hi"}]}' | tail -c 500
sleep 10
docker logs --tail 30 lobehub 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
