#!/usr/bin/env bash
# LiveKit Agents is a library. Its OpenAI plugin is asked for one chat reply.
set -u
cat > "$HOME/probe_livekit.py" <<'PY'
import asyncio
from livekit.agents.llm import ChatContext
from livekit.plugins import openai

async def main():
    ctx = ChatContext()
    ctx.add_message(role="user", content="Say hi")
    async with openai.LLM(model="gpt-4o-mini").chat(chat_ctx=ctx) as stream:
        async for _ in stream:
            pass

asyncio.run(main())
PY
"$HOME/venv/bin/python" "$HOME/probe_livekit.py" 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
