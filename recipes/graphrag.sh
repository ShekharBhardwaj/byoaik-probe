#!/usr/bin/env bash
# GraphRAG, as its getting-started page describes: make a project folder with
# its init command, put one small text file in it, and build the index. The
# index step is what calls the model.
set -u
mkdir -p "$HOME/rag/input"
printf 'The sky is blue because air scatters blue light more than red light.\n%.0s' $(seq 1 40) > "$HOME/rag/input/probe.txt"
"$HOME/venv/bin/graphrag" init --root "$HOME/rag" > /dev/null 2>&1
printf 'GRAPHRAG_API_KEY=%s\n' "$GRAPHRAG_API_KEY" > "$HOME/rag/.env"
"$HOME/venv/bin/graphrag" index --root "$HOME/rag" 2>&1 | tail -n 30 | sed "s/$GRAPHRAG_API_KEY/<test key>/g"
exit 0
