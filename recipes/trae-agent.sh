#!/usr/bin/env bash
# Trae Agent, installed from its repository as its README describes. It reads a
# config file, written here from the project's own example with OpenAI as the
# one provider and the test key in it. One task is run.
set -u
cd "$HOME/trae-agent"
cat > trae_config.yaml <<YAML
agents:
    trae_agent:
        enable_lakeview: false
        model: trae_agent_model
        max_steps: 2
        tools:
            - bash
            - task_done
model_providers:
    openai:
        api_key: $OPENAI_API_KEY
        provider: openai
models:
    trae_agent_model:
        model_provider: openai
        model: gpt-4o
        max_tokens: 1024
        temperature: 0.5
        top_p: 1
        top_k: 0
        max_retries: 1
        parallel_tool_calls: true
YAML
.venv/bin/trae-cli run 'Say hi' --config-file trae_config.yaml 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
