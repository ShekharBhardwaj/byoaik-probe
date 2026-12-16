#!/usr/bin/env bash
# Open Notebook, run from its Docker image with the SurrealDB its compose file
# uses, and driven through the HTTP calls its web page makes: save an OpenAI key
# as a credential, test it, add one model, make a notebook and a chat session,
# send one message.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name surrealdb --network "$PROBE_NET" --user root surrealdb/surrealdb:v2 \
  start --log info --user root --pass root memory > /dev/null
docker run -d --name open-notebook --network "$PROBE_NET" -p 127.0.0.1:5055:5055 \
  -e OPEN_NOTEBOOK_ENCRYPTION_KEY=probe-encryption-key -e SURREAL_URL=ws://surrealdb:8000/rpc \
  -e SURREAL_USER=root -e SURREAL_PASSWORD=root -e SURREAL_NAMESPACE=open_notebook -e SURREAL_DATABASE=open_notebook \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt -e NODE_EXTRA_CA_CERTS=/probe-ca.crt \
  lfnovo/open_notebook:v1-latest > /dev/null
B=http://127.0.0.1:5055
for _ in $(seq 1 120); do curl -sf -o /dev/null -m 5 "$B/health" && break; sleep 2; done
curl -sS -o /dev/null -w "health: %{http_code}\n" -m 5 "$B/health" || { docker logs --tail 60 open-notebook; exit 1; }
J='Content-Type: application/json'
id() { python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("id",""))
except Exception: print("")'; }
CRED="$(curl -sS "$B/api/credentials" -H "$J" -d "{\"name\":\"probe\",\"provider\":\"openai\",\"modalities\":[\"language\"],\"api_key\":\"$OPENAI_API_KEY\"}" | id)"
echo "credential: $CRED"
curl -sS -m 60 -w "\ntest credential: %{http_code}\n" -X POST "$B/api/credentials/$CRED/test" | sed "s/$OPENAI_API_KEY/<test key>/g" | tail -c 300
MODEL="$(curl -sS "$B/api/models" -H "$J" -d "{\"name\":\"gpt-4o-mini\",\"provider\":\"openai\",\"type\":\"language\",\"credential\":\"$CRED\"}" | id)"
NB="$(curl -sS "$B/api/notebooks" -H "$J" -d '{"name":"probe"}' | id)"
S="$(curl -sS "$B/api/chat/sessions" -H "$J" -d "{\"notebook_id\":\"$NB\",\"title\":\"probe\",\"model_override\":\"$MODEL\"}" | id)"
echo "model: $MODEL notebook: $NB session: $S"
curl -sS -m 120 -w "\nchat: %{http_code}\n" "$B/api/chat/execute" -H "$J" \
  -d "{\"session_id\":\"$S\",\"message\":\"Say hi\",\"context\":{\"sources\":[],\"notes\":[]},\"model_override\":\"$MODEL\"}" | sed "s/$OPENAI_API_KEY/<test key>/g" | tail -c 400
sleep 8
docker logs --tail 25 open-notebook 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
