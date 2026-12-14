#!/usr/bin/env bash
# Kotaemon, run from its Docker image (the "lite" one its README names) with
# the key in the server's environment as OPENAI_API_KEY, which is the way its
# .env.example and flowsettings.py take it. The app is a Gradio page with no
# named API, so the steps below press the page's own buttons over the same
# HTTP calls the page makes (POST /queue/join, then read /queue/data), finding
# each button in the page's /config:
#   1. sign in as the default admin/admin user (the "Login" button),
#   2. press "Test" for the model named "openai" in Resources > LLMs and
#      Embeddings, which sends the message "Hi" to the provider,
#   3. send one chat message (the chat box's submit, then the chat function).
# No browser is used. Step 3 depends on page state a browser would fill in, so
# it is tried and reported but the run does not depend on it.
# $PROBE_NET is the watched Docker network and $PROBE_CA the certificate bundle
# a container needs in order to be read by the probe.
set -u
docker run -d --name kotaemon --network "$PROBE_NET" -p 127.0.0.1:7861:7860 \
  -e GRADIO_SERVER_NAME=0.0.0.0 -e GRADIO_SERVER_PORT=7860 \
  -e OPENAI_API_KEY="$OPENAI_API_KEY" -e OPENAI_API_BASE=https://api.openai.com/v1 -e OPENAI_CHAT_MODEL=gpt-4o-mini \
  -v "$PROBE_CA:/probe-ca.crt:ro" -e SSL_CERT_FILE=/probe-ca.crt -e REQUESTS_CA_BUNDLE=/probe-ca.crt \
  ghcr.io/cinnamon/kotaemon:main-lite > /dev/null
B=http://127.0.0.1:7861
# /config is served by the Gradio app itself, so it answers only once the app is built.
for _ in $(seq 1 240); do curl -sf -o /dev/null -m 5 "$B/config" && break; sleep 2; done
curl -sS -o /dev/null -w "server: %{http_code}\n" -m 5 "$B/config" || echo "server did not answer"

B="$B" python3 - <<'PY' 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"
import json, os, re, urllib.request, uuid

B = os.environ["B"]
try:
    cfg = json.load(urllib.request.urlopen(B + "/config", timeout=20))
except Exception as e:
    print("could not read /config:", e)
    raise SystemExit(0)
P = B + (cfg.get("api_prefix") or "")
print("gradio version:", cfg.get("version"))
comps = {c["id"]: c for c in cfg["components"]}
deps = cfg["dependencies"]
for i, d in enumerate(deps):
    d.setdefault("id", i)
session = uuid.uuid4().hex
known = {}  # latest value of each page component, as the page would hold it


def ctype(cid):
    return comps.get(cid, {}).get("type", "")


def cvalue(cid):
    return (comps.get(cid, {}).get("props") or {}).get("value")


def targets(d):
    return [(t[0], t[1]) for t in d.get("targets", []) if isinstance(t, list) and len(t) == 2]


def call(d, overrides, label, wait=90):
    """Run one page event: overrides maps position in the input list to a value."""
    data = []
    for pos, cid in enumerate(d["inputs"]):
        if pos in overrides:
            data.append(overrides[pos])
        elif ctype(cid) == "state":
            data.append(None)  # the server keeps these per session
        else:
            data.append(known.get(cid, cvalue(cid)))
    body = json.dumps({"data": data, "fn_index": d["id"], "session_hash": session,
                       "event_data": None, "trigger_id": None}).encode()
    try:
        req = urllib.request.Request(P + "/queue/join", body, {"Content-Type": "application/json"})
        ev = json.load(urllib.request.urlopen(req, timeout=30)).get("event_id")
        stream = urllib.request.urlopen(P + "/queue/data?session_hash=" + session, timeout=wait)
        for raw in stream:
            line = raw.decode("utf-8", "replace").strip()
            if not line.startswith("data:"):
                continue
            m = json.loads(line[5:])
            if m.get("event_id") not in (None, ev):
                continue
            if m.get("msg") == "process_completed":
                out = (m.get("output") or {}).get("data") or []
                for cid, v in zip(d["outputs"], out):
                    if isinstance(v, dict) and v.get("__type__") == "update":
                        if "value" in v:
                            known[cid] = v["value"]
                    elif ctype(cid) != "state":
                        known[cid] = v
                text = re.sub(r"<[^>]+>", " ", json.dumps(out, ensure_ascii=False))
                print(f"{label}: success={m.get('success')} {text[:400]}")
                if not m.get("success"):
                    print(f"{label}: error {json.dumps(m.get('output'))[:300]}")
                stream.close()
                return m.get("success"), out
            if m.get("msg") in ("close_stream", "unexpected_error"):
                print(f"{label}: stream ended with {m.get('msg')} {str(m)[:200]}")
                break
        stream.close()
    except Exception as e:
        print(f"{label}: failed, {type(e).__name__}: {str(e)[:200]}")
    return False, []


def button_deps(text):
    ids = {cid for cid, c in comps.items() if c.get("type") == "button" and cvalue(cid) == text}
    return [d for d in deps if any(t in ids and ev == "click" for t, ev in targets(d))]


# 1. Sign in. The Login button's event takes [username, password].
login = [d for d in button_deps("Login") if len(d["inputs"]) == 2]
if login:
    call(login[0], {0: "admin", 1: "admin"}, "sign in")
else:
    print("sign in: Login button not found in /config")

# 2. The Test button in Resources. Its event takes [model name, spec as YAML]
#    and writes to one log box. "{}" means: use the saved spec as it is.
tests = [d for d in button_deps("Test") if len(d["inputs"]) == 2 and len(d["outputs"]) == 1]
print("Test buttons found:", len(tests))
for n, d in enumerate(tests):
    call(d, {0: "openai", 1: "{}"}, f"test connection {n + 1}")

# 3. One chat message. The chat box is the only multimodal textbox; its submit
#    event has seven inputs and is followed, on success, by the chat function.
boxes = {cid for cid, c in comps.items() if c.get("type") == "multimodaltextbox"}
submit = [d for d in deps if any(t in boxes and ev == "submit" for t, ev in targets(d)) and len(d["inputs"]) == 7]
if submit:
    s = submit[0]
    ov = {0: {"text": "Say hi", "files": []}, 1: []}
    if ctype(s["inputs"][6]) != "state" and not known.get(s["inputs"][6], cvalue(s["inputs"][6])):
        ov[6] = []
    ok, _ = call(s, ov, "submit message")
    chat = [d for d in deps if d.get("trigger_after") == s["id"] and len(d["inputs"]) >= 11]
    if ok and chat:
        call(chat[0], {}, "chat", wait=120)
    else:
        print("chat: not run (submit ok:", ok, ", chat function found:", bool(chat), ")")
else:
    print("chat: chat box submit event not found in /config")
PY

sleep 8
docker logs --tail 40 kotaemon 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-220
exit 0
