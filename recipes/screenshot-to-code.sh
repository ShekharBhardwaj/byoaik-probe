#!/usr/bin/env bash
# screenshot-to-code, its backend run as a server on this machine (there is no
# published image; the install step clones the repository and installs the
# backend's locked dependencies with Poetry, as its README describes).
# The key is given the documented way for a self-hosted backend: the
# OPENAI_API_KEY environment variable (README: backend/.env; backend/config.py
# reads it from the environment). No other provider key is set, so the backend
# picks its OpenAI-only models by itself (the model cannot be chosen by the
# caller). Then one "create from image" generation is requested over the same
# WebSocket route the web page uses (/generate-code), with the same JSON
# message the page sends and a tiny PNG as the screenshot. The key fields in
# that message are left empty, so the server uses the key from its environment.
# Chromium for the optional screenshot preview is not installed; the backend
# checks for it at start, logs that it is missing and carries on.
set -u
APP="$HOME/screenshot-to-code/backend"
PORT=7001
B="http://127.0.0.1:$PORT"
cd "$APP" || { echo "backend folder missing"; exit 0; }
.venv/bin/python -m uvicorn main:app --host 127.0.0.1 --port "$PORT" > "$HOME/work/stc.log" 2>&1 &
SERVER=$!
# /api/capabilities answers only after the start-up checks have finished.
for _ in $(seq 1 120); do curl -sf -o /dev/null -m 20 "$B/api/capabilities" && break; sleep 2; done
curl -sS -o /dev/null -m 20 -w "backend status page: %{http_code}\n" "$B/"
curl -sS -m 20 -w "\ncapabilities: %{http_code}\n" "$B/api/capabilities"

cat > "$HOME/work/stc_generate.py" <<'PY'
# Sends one generation request over the WebSocket, the way the web page does,
# and prints a short line for each kind of message that comes back.
import asyncio, base64, json, struct, sys, zlib
from websockets.asyncio.client import connect


def tiny_png() -> str:
    # A valid 16x16 white PNG, built here so nothing is downloaded.
    w = h = 16
    raw = b"".join(b"\x00" + b"\xff\xff\xff" * w for _ in range(h))

    def chunk(kind: bytes, data: bytes) -> bytes:
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))

    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw))
        + chunk(b"IEND", b"")
    )
    return "data:image/png;base64," + base64.b64encode(png).decode()


PARAMS = {
    # the generation request
    "generationType": "create",
    "inputMode": "image",
    "prompt": {"text": "", "images": [tiny_png()], "videos": []},
    "history": [],
    "isAssetExtractionEnabled": False,
    # the page's settings, sent along with every request
    "generatedCodeConfig": "html_tailwind",
    "openAiApiKey": None,
    "openAiBaseURL": None,
    "anthropicApiKey": None,
    "geminiApiKey": None,
    "replicateApiKey": None,
    "screenshotOneApiKey": None,
    "isImageGenerationEnabled": False,
    "editorTheme": "cobalt",
    "codeGenerationModel": "gpt-5.5 (low thinking)",
    "selectedDesignSystemId": None,
    "isTermOfServiceAccepted": False,
    "designSystem": None,
}


async def main(url: str) -> None:
    seen: dict[str, int] = {}
    try:
        async with connect(url, max_size=None, open_timeout=30) as ws:
            await ws.send(json.dumps(PARAMS))
            print("request sent")
            async for raw in ws:
                msg = json.loads(raw)
                kind = str(msg.get("type"))
                seen[kind] = seen.get(kind, 0) + 1
                if kind in ("error", "variantError", "variantCount", "variantModels"):
                    text = msg.get("value") or json.dumps(msg.get("data"))
                    print(f"{kind} [{msg.get('variantIndex')}]: {str(text)[:200]}")
            print(f"socket closed: {ws.close_code} {ws.close_reason}")
    except Exception as exc:  # a close with an app error code also lands here
        print(f"socket ended: {type(exc).__name__}: {str(exc)[:200]}")
    print("messages:", json.dumps(seen))


try:
    asyncio.run(asyncio.wait_for(main(sys.argv[1]), timeout=150))
except Exception as exc:
    print(f"gave up: {type(exc).__name__}")
PY
.venv/bin/python "$HOME/work/stc_generate.py" "ws://127.0.0.1:$PORT/generate-code" 2>&1 | sed "s/$OPENAI_API_KEY/<test key>/g"

sleep 8
echo "--- server log (tail) ---"
tail -40 "$HOME/work/stc.log" | sed "s/$OPENAI_API_KEY/<test key>/g" | cut -c1-400
kill "$SERVER" 2>/dev/null
exit 0
