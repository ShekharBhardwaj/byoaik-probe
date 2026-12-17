#!/usr/bin/env bash
# Agno, used the way its README does: one agent given a message.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
try:
    from agno.agent import Agent
    from agno.models.openai import OpenAIChat
    Agent(model=OpenAIChat(id="gpt-4o-mini")).print_response("Say hi")
except BaseException as e:
    print("ended:", type(e).__name__, str(e)[:300])
time.sleep(20)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
