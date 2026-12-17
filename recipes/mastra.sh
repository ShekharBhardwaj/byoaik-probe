#!/usr/bin/env bash
# Mastra, used the way its docs do: a project with one agent, started with
# mastra dev, which serves it. The agent is sent one message.
set -u
mkdir -p src/mastra
cat > src/mastra/index.ts <<'T'
import { Mastra } from "@mastra/core";
import { Agent } from "@mastra/core/agent";
const hello = new Agent({ id: "hello", name: "hello", instructions: "Be brief.", model: "openai/gpt-4o-mini" });
export const mastra = new Mastra({ agents: { hello } });
T
npx mastra dev > dev.log 2>&1 &
for _ in $(seq 1 60); do curl -s -o /dev/null -m 3 http://localhost:4111/api/agents && break; sleep 2; done
curl -sS -m 60 -w "\nagent: %{http_code}\n" http://localhost:4111/api/agents/hello/generate -H 'Content-Type: application/json' -d '{"messages":"Say hi"}' | tail -c 400 | sed "s/$OPENAI_API_KEY/<test key>/g"
sleep 10
tail -n 20 dev.log | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
