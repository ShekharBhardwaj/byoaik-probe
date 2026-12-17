#!/usr/bin/env bash
# Ragas, used the way its docs do: evaluate() on one sample with one metric.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
try:
    from langchain_openai import ChatOpenAI
    from ragas import EvaluationDataset, RunConfig, evaluate
    from ragas.llms import LangchainLLMWrapper
    from ragas.metrics import AspectCritic
    llm = LangchainLLMWrapper(ChatOpenAI(model="gpt-4o-mini", max_retries=0))
    d = EvaluationDataset.from_list([{"user_input": "Say hi", "response": "Hi"}])
    print(evaluate(d, metrics=[AspectCritic(name="polite", definition="Is the response polite?", llm=llm)], llm=llm, run_config=RunConfig(max_retries=1, timeout=60)))
except BaseException as e:
    print("ended:", type(e).__name__, str(e)[:300])
time.sleep(20)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
