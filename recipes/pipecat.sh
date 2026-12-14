#!/usr/bin/env bash
# Pipecat is a library. Its OpenAI service is asked for one reply. No voice
# pipeline is started.
set -u
cat > "$HOME/probe_pipecat.py" <<'PY'
import asyncio, os
from pipecat.services.openai.llm import OpenAILLMService
from pipecat.processors.aggregators.llm_context import LLMContext

async def main():
    svc = OpenAILLMService(api_key=os.environ["OPENAI_API_KEY"], model="gpt-4o-mini")
    print(await svc.run_inference(LLMContext(messages=[{"role": "user", "content": "Say hi"}])))

asyncio.run(main())
PY
"$HOME/venv/bin/python" "$HOME/probe_pipecat.py" 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
