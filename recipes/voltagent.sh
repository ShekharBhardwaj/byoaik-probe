#!/usr/bin/env bash
# VoltAgent is a library. One agent is made with OpenAI as its model and asked
# one thing.
set -u
cd "$HOME/volt"
cat > probe.mjs <<'JS'
import { Agent } from "@voltagent/core";
import { openai } from "@ai-sdk/openai";
const agent = new Agent({ name: "probe", instructions: "Be brief.", model: openai("gpt-4o-mini") });
try { console.log((await agent.generateText("Say hi")).text); } catch (e) { console.log(String(e).slice(0, 400)); }
process.exit(0);
JS
node probe.mjs 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
