#!/usr/bin/env bash
# BeeAI, used the way its README does: an agent with one tool is given a task.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
try:
    import asyncio
    from beeai_framework.agents.requirement import RequirementAgent
    from beeai_framework.backend import ChatModel
    from beeai_framework.tools.think import ThinkTool
    async def main():
        print(await RequirementAgent(llm=ChatModel.from_name("openai:gpt-4o-mini"), tools=[ThinkTool()]).run("Say hi"))
    asyncio.run(main())
except BaseException as e:
    print("ended:", type(e).__name__, str(e)[:300])
time.sleep(20)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
