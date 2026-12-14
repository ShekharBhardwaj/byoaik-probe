#!/usr/bin/env bash
# GraphRAG, as its getting-started page describes: its init command makes a
# project (it asks which models to use), one small text file is added, and the
# index is built. The index step is what calls the model.
set -u
G="$HOME/venv/bin/graphrag"
mkdir -p "$HOME/rag" && cd "$HOME/rag"
"$G" init --model gpt-4o-mini --embedding text-embedding-3-small 2>&1 | tail -n 5 || true
[ -f settings.yaml ] || printf 'gpt-4o-mini\ntext-embedding-3-small\n' | "$G" init 2>&1 | tail -n 5
mkdir -p input
for i in $(seq 1 40); do echo 'The sky is blue because air scatters blue light more than red light.'; done > input/probe.txt
printf 'GRAPHRAG_API_KEY=%s\n' "$GRAPHRAG_API_KEY" > .env
"$G" index 2>&1 | tail -n 30 | sed "s/$GRAPHRAG_API_KEY/<test key>/g"
exit 0
