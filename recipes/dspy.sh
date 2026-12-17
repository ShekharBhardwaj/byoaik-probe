#!/usr/bin/env bash
# DSPy, used the way its docs do: a language model is configured and a small
# program asks it a question.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
try:
    import dspy
    dspy.configure(lm=dspy.LM("openai/gpt-4o-mini", cache=False, num_retries=0))
    print(dspy.ChainOfThought("question -> answer")(question="Say hi"))
except BaseException as e:
    print("ended:", type(e).__name__, str(e)[:300])
time.sleep(20)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
