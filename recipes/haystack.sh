#!/usr/bin/env bash
# Haystack, used the way its quickstart does: one generator in a pipeline.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
from haystack import Pipeline
from haystack.components.generators.chat import OpenAIChatGenerator
from haystack.dataclasses import ChatMessage
p = Pipeline()
p.add_component("llm", OpenAIChatGenerator(model="gpt-4o-mini"))
try:
    print(p.run({"llm": {"messages": [ChatMessage.from_user("Say hi")]}}))
except Exception as e:
    print("pipeline ended:", type(e).__name__, str(e)[:200])
time.sleep(15)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
