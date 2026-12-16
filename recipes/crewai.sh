#!/usr/bin/env bash
# CrewAI, used the way its quickstart does: one agent, one task, one crew.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
from crewai import Agent, Crew, Task
a = Agent(role="Greeter", goal="Greet", backstory="Friendly", llm="gpt-4o-mini")
t = Task(description="Say hi", expected_output="A greeting", agent=a)
try:
    print(Crew(agents=[a], tasks=[t]).kickoff())
except Exception as e:
    print("crew ended:", type(e).__name__, str(e)[:200])
time.sleep(20)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
