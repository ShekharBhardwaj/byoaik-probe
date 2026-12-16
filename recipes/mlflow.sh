#!/usr/bin/env bash
# MLflow: one tracked run with one metric, kept in a local file, and the one
# model call an LLM-judge metric makes.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
import mlflow
mlflow.set_tracking_uri("sqlite:///probe.db")
mlflow.set_experiment("probe")
with mlflow.start_run():
    mlflow.log_metric("greeting", 1)
from mlflow.metrics.genai.model_utils import score_model_on_payload
try:
    print(score_model_on_payload("openai:/gpt-4o-mini", "Say hi"))
except Exception as e:
    print("call ended:", type(e).__name__, str(e)[:200])
time.sleep(30)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
