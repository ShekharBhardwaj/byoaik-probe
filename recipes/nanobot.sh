#!/usr/bin/env bash
# nanobot keeps its settings in ~/.nanobot/config.json. Its own onboard command
# writes the file; OpenAI and the test key are then set in it, and one message
# is sent with its single-shot mode.
set -u
nanobot onboard < /dev/null > /dev/null 2>&1
python3 - <<PY
import json, os
p = os.path.expanduser("~/.nanobot/config.json")
c = json.load(open(p)) if os.path.exists(p) else {}
c.setdefault("providers", {}).setdefault("openai", {})["apiKey"] = os.environ["OPENAI_API_KEY"]
d = c.setdefault("agents", {}).setdefault("defaults", {})
d["model"] = "openai/gpt-4o-mini"
d["provider"] = "openai"
os.makedirs(os.path.dirname(p), exist_ok=True)
json.dump(c, open(p, "w"), indent=2)
PY
nanobot agent -m 'Say hi' 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
