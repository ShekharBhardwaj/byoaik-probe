#!/usr/bin/env bash
# Graphiti, created the way its README does, then its model client is asked
# once. No graph database is running, so nothing is stored.
set -u
cat > "$HOME/probe_run.py" <<'P'
import asyncio
from graphiti_core import Graphiti
from graphiti_core.driver.neo4j_driver import Neo4jDriver
from graphiti_core.prompts.models import Message
async def main():
    g = Graphiti(graph_driver=Neo4jDriver("bolt://localhost:7687", "neo4j", "password"))
    try:
        print(await g.llm_client.generate_response([Message(role="user", content="Say hi")]))
    except Exception as e:
        print("call ended:", type(e).__name__, str(e)[:200])
    await asyncio.sleep(15)
asyncio.run(main())
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
