#!/usr/bin/env bash
# AutoGen, used the way its README does: one assistant agent given a task.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
try:
    import asyncio
    from autogen_agentchat.agents import AssistantAgent
    from autogen_ext.models.openai import OpenAIChatCompletionClient
    async def main():
        c = OpenAIChatCompletionClient(model="gpt-4o-mini")
        print(await AssistantAgent("assistant", model_client=c).run(task="Say hi"))
    asyncio.run(main())
except BaseException as e:
    print("ended:", type(e).__name__, str(e)[:300])
time.sleep(20)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
