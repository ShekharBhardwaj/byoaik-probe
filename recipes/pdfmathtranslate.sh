#!/usr/bin/env bash
# PDFMathTranslate: a one-page PDF is made, then translated with OpenAI as the
# translation service.
set -u
cd "$HOME"
"$HOME/venv/bin/python" -c "import fitz; d=fitz.open(); p=d.new_page(); p.insert_text((72,100),'The sky is blue because air scatters blue light.'); d.save('probe.pdf')"
"$HOME/venv/bin/pdf2zh" probe.pdf -s openai -li en -lo zh 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
