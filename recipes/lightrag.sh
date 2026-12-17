#!/usr/bin/env bash
# LightRAG, used the way its OpenAI example does: a text is added and asked
# about, then its model function is called once.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
try:
    import asyncio, os
    from lightrag import LightRAG, QueryParam
    from lightrag.llm.openai import gpt_4o_mini_complete, openai_embed
    os.makedirs("rag", exist_ok=True)
    async def main():
        try:
            r = LightRAG(working_dir="rag", embedding_func=openai_embed, llm_model_func=gpt_4o_mini_complete)
            await r.initialize_storages()
            await r.ainsert("The sky is blue.")
            print(await r.aquery("What colour is the sky?", param=QueryParam(mode="hybrid")))
        except Exception as e:
            print("rag ended:", type(e).__name__, str(e)[:200])
        print(await gpt_4o_mini_complete("Say hi"))
    asyncio.run(main())
except BaseException as e:
    print("ended:", type(e).__name__, str(e)[:300])
time.sleep(20)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
