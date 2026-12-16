#!/usr/bin/env bash
# OpenTutor: the API server from the project's repository, built with its own
# Dockerfile the way its compose file does (requirements-core.txt) and started
# with the compose file's settings. The key is given the documented way, in the
# server's environment with LLM_PROVIDER=openai. Then the calls its web page
# makes: test the connection, create a course, send one chat message.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name opentutor --user root --network "$PROBE_NET" -p 127.0.0.1:8000:8000 \
  -e DATABASE_URL=sqlite+aiosqlite:////tmp/opentutor.db -e AUTH_ENABLED=false -e DEPLOYMENT_MODE=single_user \
  -e LLM_PROVIDER=openai -e LLM_MODEL=gpt-4o-mini -e OPENAI_API_KEY="$OPENAI_API_KEY" \
  -e APP_AUTO_CREATE_TABLES=true -e APP_AUTO_SEED_SYSTEM=true -e APP_RUN_SCHEDULER=false -e APP_RUN_ACTIVITY_ENGINE=false \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  probe-opentutor > /dev/null
B=http://127.0.0.1:8000
for _ in $(seq 1 90); do curl -sf -o /dev/null -m 5 "$B/api/health" && break; sleep 2; done
curl -sS -o /dev/null -w "health: %{http_code}\n" -m 30 "$B/api/health" || { docker logs --tail 60 opentutor; exit 1; }
J='Content-Type: application/json'
curl -sS -m 60 -w "\ntest connection: %{http_code}\n" "$B/api/preferences/runtime/llm/test" -H "$J" \
  -d '{"provider":"openai","model":"gpt-4o-mini"}' | sed "s/$OPENAI_API_KEY/<test key>/g" | tail -c 300
COURSE="$(curl -sS "$B/api/courses/" -H "$J" -d '{"name":"probe"}' | python3 -c 'import json,sys; print(json.load(sys.stdin).get("id",""))')"
echo "course: $COURSE"
curl -sS -m 90 -w "\nchat: %{http_code}\n" "$B/api/chat/" -H "$J" -d "{\"course_id\":\"$COURSE\",\"message\":\"Say hi\"}" | sed "s/$OPENAI_API_KEY/<test key>/g" | tail -c 400
sleep 6
docker logs --tail 25 opentutor 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
