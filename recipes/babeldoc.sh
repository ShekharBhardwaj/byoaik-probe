#!/usr/bin/env bash
# BabelDOC: a one-page PDF is made, then translated with OpenAI. The key is
# passed on the command line, as its README shows.
set -u
cd "$HOME"
"$HOME/venv/bin/python" -c "import fitz; d=fitz.open(); p=d.new_page(); p.insert_text((72,100),'The sky is blue because air scatters blue light.'); d.save('probe.pdf')"
babeldoc --openai --openai-model gpt-4o-mini --openai-base-url https://api.openai.com/v1 --openai-api-key "$OPENAI_API_KEY" --files probe.pdf 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
