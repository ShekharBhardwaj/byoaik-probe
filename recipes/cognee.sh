#!/usr/bin/env bash
# Cognee, used the way its README does: a text is remembered, then asked about.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
try:
    import asyncio, cognee
    async def main():
        for step in (lambda: cognee.add("The sky is blue."), lambda: cognee.cognify(), lambda: cognee.search("What colour is the sky?")):
            try:
                print(await step())
            except Exception as e:
                print("step ended:", type(e).__name__, str(e)[:200])
        await asyncio.sleep(60)
    asyncio.run(main())
except BaseException as e:
    print("ended:", type(e).__name__, str(e)[:300])
time.sleep(20)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$LLM_API_KEY/<test key>/g"
exit 0
