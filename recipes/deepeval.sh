#!/usr/bin/env bash
# DeepEval, used the way its quickstart does: one test case, one metric.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
from deepeval import evaluate
from deepeval.metrics import AnswerRelevancyMetric
from deepeval.test_case import LLMTestCase
try:
    evaluate([LLMTestCase(input="Say hi", actual_output="Hi")], [AnswerRelevancyMetric(model="gpt-4o-mini")])
except Exception as e:
    print("evaluation ended:", type(e).__name__, str(e)[:200])
time.sleep(15)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
