#!/usr/bin/env bash
# LlamaIndex, used the way its README does: a document is indexed and asked
# about. The index is the first thing to call the provider.
set -u
cat > "$HOME/probe_run.py" <<'P'
import time
try:
    import os
    os.makedirs("data", exist_ok=True); open("data/a.txt", "w").write("The sky is blue.")
    from llama_index.core import SimpleDirectoryReader, VectorStoreIndex
    try:
        i = VectorStoreIndex.from_documents(SimpleDirectoryReader("data").load_data())
        print(i.as_query_engine().query("What colour is the sky?"))
    except Exception as e:
        print("index ended:", type(e).__name__, str(e)[:200])
    from llama_index.llms.openai import OpenAI
    OpenAI(model="gpt-4o-mini", max_retries=0).complete("Say hi")
except BaseException as e:
    print("ended:", type(e).__name__, str(e)[:300])
time.sleep(20)
P
"$HOME/venv/bin/python" "$HOME/probe_run.py" 2>&1 | tail -n 30 | cut -c1-400 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
