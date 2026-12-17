#!/usr/bin/env bash
# smolagents, used the way its README does: a code agent given a task.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
try:
    from smolagents import CodeAgent, OpenAIServerModel
    CodeAgent(tools=[], model=OpenAIServerModel(model_id="gpt-4o-mini"), max_steps=1).run("Say hi")
except BaseException as e:
    print("ended:", type(e).__name__, str(e)[:300])
time.sleep(20)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
