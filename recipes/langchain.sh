#!/usr/bin/env bash
# LangChain, used the way its docs do: an agent with one tool is given a task.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
try:
    from langchain.agents import create_agent
    def weather(city: str) -> str:
        """Weather for a city."""
        return "sunny"
    print(create_agent("openai:gpt-4o-mini", tools=[weather]).invoke({"messages": [{"role": "user", "content": "Say hi"}]}))
except BaseException as e:
    print("ended:", type(e).__name__, str(e)[:300])
time.sleep(20)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
