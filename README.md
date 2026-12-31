# BYOAIK probe

When you give an AI tool your API key, where does the key actually go?

This repository answers that by running the tool and watching. It is the runtime check behind the "Runtime Verified" listings on [BYOAIK](https://www.byoaik.com), a directory of AI tools that run on your own key. Everything needed to repeat a result is here: the recipes, the scripts, the results, and the logs of the runs that produced them.

## How a probe works

1. **A throwaway machine.** Each tool gets a fresh GitHub Actions runner, used once.
2. **A normal install.** The tool is installed the way its README says, by an unprivileged user. The network is open and nothing is recorded yet.
3. **Interception.** Every connection that user then makes to port 80 or 443 is redirected into [mitmproxy](https://mitmproxy.org), whatever proxy settings the tool honours. Anything else it tries (other ports, UDP, IPv6) is refused and logged. Name lookups through the machine's own name server are the exception. The probe checks that interception works before it runs the tool.
4. **A made-up key.** A random string shaped like a real provider key. It works nowhere.
5. **One command.** Usually the tool's own one-shot mode, asked to "Say hi".
6. **The record.** For every host contacted: its name, the endpoints called, and whether the key was in the URL, a header or the body. Header values and bodies are never stored.

The provider answers 401, which is fine. What is observed is where the key goes, not what comes back.


Some web apps are opened in a real browser. The browser is Playwright's Chromium (`probe/browser`), run in a container on the same watched network as the app, so what the page itself loads is recorded too. A recipe's `browser` file holds the steps: where the key is typed, what is clicked. The browser accepts the probe's certificate and has QUIC turned off; nothing else about it is changed. A browser extension is tested the same way: its unpacked build is loaded into that browser and the steps are done on the extension's own settings page.

## What an observation is, and is not

It is one command, with one provider, on one version, on Linux. It shows where the key went on that run.

- It does not exercise every feature of the tool.
- It says nothing about a later version.
- Installation is not observed.
- A host listed under "other" was contacted without the key. What those requests carried is not published here.
- A host listed as "unread" refused the probe's certificate, so its traffic could not be read. Its name is known; its contents are not.
- Of the desktop apps, only those with a Linux version that can be driven by a script are covered.

A run in which the key was never seen going anywhere is not recorded at all. It usually means the recipe is wrong.

## Results

| Tool | Key sent to | Also contacted, without the key | Runs |
|---|---|---|---|
| [agentic-ledger](observations/agentic-ledger.json) | `api.openai.com` | none | 2 |
| [agno](observations/agno.json) | `api.openai.com` | none | 3 |
| [aichat](observations/aichat.json) | `api.openai.com` | none | 2 |
| [aicommits](observations/aicommits.json) | `api.openai.com` | none | 2 |
| [aider](observations/aider.json) | `api.anthropic.com` | `pypi.org`, `raw.githubusercontent.com`, `us.i.posthog.com` (1 of 3 runs) | 3 |
| [anythingllm](observations/anythingllm.json) | `api.openai.com` | `app.posthog.com`, `models.dev`, `raw.githubusercontent.com` | 4 |
| [autogen](observations/autogen.json) | `api.openai.com` | none | 2 |
| [babeldoc](observations/babeldoc.json) | `api.openai.com` | `huggingface.co`, `mobile.events.data.microsoft.com`, `raw.githubusercontent.com`, `us.aws.cdn.hf.co`, `www.modelscope.cn` (1 of 2 runs); unread: `www.modelscope.cn` (1 of 2 runs) | 2 |
| [beeai-framework](observations/beeai-framework.json) | `api.openai.com` | none | 2 |
| [bifrost](observations/bifrost.json) | `api.openai.com` | `getbifrost.ai` | 3 |
| [bilingual-book-maker](observations/bilingual-book-maker.json) | `api.openai.com` | none | 2 |
| [bolt-diy](observations/bolt-diy.json) | `api.openai.com` | `openrouter.ai` | 2 |
| [browser-use](observations/browser-use.json) | `api.openai.com` | `eu.i.posthog.com` | 2 |
| [claude-code](observations/claude-code.json) | `api.anthropic.com` | `downloads.claude.ai`, `http-intake.logs.us5.datadoghq.com` | 2 |
| [cline](observations/cline.json) | `api.anthropic.com` | `data.cline.bot` (2 of 3 runs), `otel.cline.bot`, `registry.npmjs.org` | 3 |
| [codewhale](observations/codewhale.json) | `api.anthropic.com` | `telemetry.codewhale.net` | 3 |
| [cognee](observations/cognee.json) | `api.openai.com` | `openaipublic.blob.core.windows.net`, `raw.githubusercontent.com` | 2 |
| [continue](observations/continue.json) | `api.openai.com` | `api.continue.dev`, `open-vsx.org` | 2 |
| [crawl4ai](observations/crawl4ai.json) | `api.openai.com` | `clients2.google.com`, `example.com`, `raw.githubusercontent.com`; unread: `www.google.com` | 2 |
| [crewai](observations/crewai.json) | `api.openai.com` | none | 3 |
| [crush](observations/crush.json) | `api.anthropic.com` | `api.github.com`, `catwalk.charm.land`, `data.charm.land`, `hyper.charm.land` | 4 |
| [deep-research](observations/deep-research.json) | `api.openai.com` | none | 2 |
| [deepeval](observations/deepeval.json) | `api.openai.com` | none | 2 |
| [dify](observations/dify.json) | `api.openai.com` | `pypi.org`, `mirrors.aliyun.com`, `pypi.tuna.tsinghua.edu.cn`, `otel.dify.ai`, `marketplace.dify.ai`, `dify-plugin-saas.305dbc7da819eb47bb3f3f3bc8927046.r2.cloudflarestorage.com`, `files.pythonhosted.org` | 2 |
| [docsgpt](observations/docsgpt.json) | `api.openai.com` | none | 2 |
| [dspy](observations/dspy.json) | `api.openai.com` | none | 3 |
| [fabric](observations/fabric.json) | `api.openai.com` | none | 2 |
| [fastgpt](observations/fastgpt.json) | `api.openai.com` | `version.rustfs.com` | 2 |
| [forge](observations/forge.json) | `api.anthropic.com`, `api.forgecode.dev` (2 of 4 runs) | none; unread: `api.forgecode.dev` (1 of 4 runs), `us.i.posthog.com` | 4 |
| [garak](observations/garak.json) | `api.openai.com` | none | 2 |
| [gemini-cli](observations/gemini-cli.json) | `generativelanguage.googleapis.com` | `play.googleapis.com` | 4 |
| [giskard](observations/giskard.json) | `api.openai.com` | `api-eu.mixpanel.com`, `ip-api.com`, `raw.githubusercontent.com` | 2 |
| [goose](observations/goose.json) | `api.openai.com` | `models.dev` | 3 |
| [gpt-load](observations/gpt-load.json) | `api.openai.com` | `models.dev`, `raw.githubusercontent.com` | 2 |
| [gpt-researcher](observations/gpt-researcher.json) | `api.openai.com` | none | 2 |
| [gptme](observations/gptme.json) | `api.openai.com` | `openaipublic.blob.core.windows.net` | 3 |
| [graphiti](observations/graphiti.json) | `api.openai.com` | none | 2 |
| [graphrag](observations/graphrag.json) | `api.openai.com` | `raw.githubusercontent.com` | 2 |
| [grok-cli](observations/grok-cli.json) | `api.x.ai` | none | 2 |
| [guidance](observations/guidance.json) | `api.openai.com` | none | 2 |
| [haystack](observations/haystack.json) | `api.openai.com` | none | 2 |
| [hugging-face-chat-ui](observations/hugging-face-chat-ui.json) | `api.openai.com` | none | 2 |
| [insitu](observations/insitu.json) (a desktop app) | `api.openai.com` | `api.github.com`, `gvt1.com` | 2 |
| [jupyter-ai](observations/jupyter-ai.json) | `api.openai.com` | none | 2 |
| [karakeep](observations/karakeep.json) | `api.openai.com` | `raw.githubusercontent.com` | 2 |
| [kilo-code](observations/kilo-code.json) | `api.anthropic.com` | `ai-gateway.kilo.ai`, `models.dev`, `us.i.posthog.com` | 3 |
| [kiss-translator](observations/kiss-translator.json) (in a browser) | `api.openai.com` | `fishjar.github.io`, `kiss-translator.rayjar.com` | 2 |
| [kong-ai-gateway](observations/kong-ai-gateway.json) | `api.openai.com` | none | 2 |
| [kotaemon](observations/kotaemon.json) | `api.openai.com` | `api.github.com`, `api.gradio.app`, `huggingface.co`, `openaipublic.blob.core.windows.net`, `raw.githubusercontent.com` | 2 |
| [kubectl-ai](observations/kubectl-ai.json) | `api.openai.com` | none | 2 |
| [langchain](observations/langchain.json) | `api.openai.com` | none | 2 |
| [langflow](observations/langflow.json) | `api.openai.com` | `api.segment.io`, `models.dev`, `pypi.org`, `raw.githubusercontent.com` | 2 |
| [langfuse](observations/langfuse.json) | `api.openai.com` | `eu.posthog.com` | 2 |
| [langgraph](observations/langgraph.json) | `api.openai.com` | none | 2 |
| [letta](observations/letta.json) | `api.openai.com` | `api.letta.com`, `registry.npmjs.org` | 3 |
| [librechat](observations/librechat.json) | `api.openai.com` | `registry.npmjs.org` | 2 |
| [lightrag](observations/lightrag.json) | `api.openai.com` | none | 2 |
| [litellm](observations/litellm.json) | `api.openai.com` | `raw.githubusercontent.com` | 3 |
| [livekit-agents](observations/livekit-agents.json) | `api.openai.com` | none | 2 |
| [llama-swap](observations/llama-swap.json) | `api.openai.com` | none | 2 |
| [llamaindex](observations/llamaindex.json) | `api.openai.com` | none | 2 |
| [llm](observations/llm.json) | `api.openai.com` | none | 3 |
| [lobechat](observations/lobechat.json) | `api.openai.com` | none | 2 |
| [markitdown](observations/markitdown.json) | `api.openai.com` | none | 2 |
| [mastra](observations/mastra.json) | `api.openai.com` | none | 2 |
| [maxkb](observations/maxkb.json) | `api.openai.com` | none | 2 |
| [mem0](observations/mem0.json) | `api.openai.com` | `us.i.posthog.com` | 4 |
| [microsoft-prompt-flow](observations/microsoft-prompt-flow.json) | `api.openai.com` | none | 2 |
| [mini-swe-agent](observations/mini-swe-agent.json) | `api.openai.com` | `raw.githubusercontent.com` | 2 |
| [mistral-vibe](observations/mistral-vibe.json) | `api.mistral.ai`, `chat.mistral.ai`, `console.mistral.ai` | `experiments.mistral.services` | 2 |
| [mlflow](observations/mlflow.json) | `api.openai.com` | none | 2 |
| [moneyprinterturbo](observations/moneyprinterturbo.json) | `api.openai.com` | none | 2 |
| [nanobot](observations/nanobot.json) | `api.openai.com` | `openaipublic.blob.core.windows.net` (1 of 2 runs) | 2 |
| [nanocoder](observations/nanocoder.json) | `api.openai.com` | `models.dev` | 2 |
| [neovate-code](observations/neovate-code.json) | `api.openai.com` | none | 2 |
| [new-api](observations/new-api.json) | `api.openai.com` | none | 2 |
| [nextchat](observations/nextchat.json) (in a browser) | `api.openai.com` | `api.github.com`, `fastly.jsdelivr.net`, `fonts.googleapis.com`, `fonts.gstatic.com`, `www.google-analytics.com`, `www.googletagmanager.com` | 2 |
| [onyx](observations/onyx.json) | `api.openai.com` | `telemetry.onyx.app`, `disposable.github.io`, `raw.githubusercontent.com` | 2 |
| [open-generative-ai](observations/open-generative-ai.json) (in a browser) | `api.muapi.ai` | `cdn.muapi.ai`, `d3adwkbyhxyrtq.cloudfront.net`, `registry.npmjs.org` | 2 |
| [open-interpreter](observations/open-interpreter.json) | `api.openai.com` | `ab.chatgpt.com`, `api.github.com`, `chatgpt.com`, `github.com`, `raw.githubusercontent.com` | 2 |
| [open-webui](observations/open-webui.json) | `api.openai.com` | `cas-server.xethub.hf.co`, `huggingface.co`, `us.aws.cdn.hf.co` | 2 |
| [openai-agents-sdk](observations/openai-agents-sdk.json) | `api.openai.com` | none | 3 |
| [openai-codex-cli](observations/openai-codex-cli.json) | `api.openai.com`, `chatgpt.com` | `github.com` | 3 |
| [opencode](observations/opencode.json) | `api.anthropic.com` | `models.opencode.ai`, `registry.npmjs.org` | 3 |
| [opencommit](observations/opencommit.json) | `api.openai.com` | `registry.npmjs.org` | 2 |
| [openhands](observations/openhands.json) | `api.openai.com` | `github.com`, `pypi.org`, `raw.githubusercontent.com` | 3 |
| [opik](observations/opik.json) | `api.openai.com` | `o168229.ingest.us.sentry.io`, `raw.githubusercontent.com`, `stats.comet.com`, `www.comet.com` | 2 |
| [paperqa2](observations/paperqa2.json) | `api.openai.com` | `raw.githubusercontent.com` | 2 |
| [perplexica](observations/perplexica.json) | `api.openai.com` | none | 2 |
| [pi](observations/pi.json) | `api.anthropic.com` | none | 3 |
| [pipecat](observations/pipecat.json) | `api.openai.com` | none | 2 |
| [plano](observations/plano.json) | `api.openai.com` | `files.pythonhosted.org`, `pypi.org` | 2 |
| [portkey-ai-gateway](observations/portkey-ai-gateway.json) | `api.openai.com` | `registry.npmjs.org` | 2 |
| [praisonai](observations/praisonai.json) | `api.openai.com` | none | 2 |
| [presenton](observations/presenton.json) | `api.openai.com` | `pypi.org`, `us.i.posthog.com` | 2 |
| [privategpt](observations/privategpt.json) | `api.openai.com` | none | 2 |
| [promptfoo](observations/promptfoo.json) | `api.openai.com` | `a.promptfoo.app`, `api.promptfoo.dev`, `r.promptfoo.app` | 4 |
| [pydanticai](observations/pydanticai.json) | `api.anthropic.com` | none | 3 |
| [qwen-code](observations/qwen-code.json) | `api.openai.com` | `models.dev`; unread: `gb4w8c3ygj-default-sea.rum.aliyuncs.com` | 4 |
| [ra-aid](observations/ra-aid.json) | `api.anthropic.com` | `raw.githubusercontent.com` | 2 |
| [ragas](observations/ragas.json) | `api.openai.com` | none | 2 |
| [ragflow](observations/ragflow.json) | `api.openai.com` | none | 2 |
| [screenshot-to-code](observations/screenshot-to-code.json) | `api.openai.com` | none | 2 |
| [shellgpt-sgpt](observations/shellgpt-sgpt.json) | `api.openai.com` | none | 2 |
| [sillytavern](observations/sillytavern.json) | `api.openai.com` | `registry.npmjs.org` | 2 |
| [smolagents](observations/smolagents.json) | `api.openai.com` | none | 3 |
| [summarize](observations/summarize.json) | `api.openai.com` | `example.com` | 2 |
| [tabby](observations/tabby.json) | `api.openai.com` | `app.tabbyml.com` | 2 |
| [trae-agent](observations/trae-agent.json) | `api.openai.com` | none | 2 |
| [txtai](observations/txtai.json) | `api.openai.com` | `raw.githubusercontent.com` | 2 |
| [voltagent](observations/voltagent.json) | `api.openai.com` | `models.dev` | 2 |

**Forge.** On one of three runs the test key was seen in a request to Forge's own host, `api.forgecode.dev` (`GET /auth/user`, in the `Authorization` header). On another run that connection was opened but not read, and on the third it was not made. In Forge's source at v2.13.21, startup looks up the signed-in user by sending the default provider's API key as a bearer token to that endpoint, in a background task ([forge_api.rs](https://github.com/antinomyhq/forge/blob/v2.13.21/crates/forge_api/src/forge_api.rs), [auth.rs](https://github.com/antinomyhq/forge/blob/v2.13.21/crates/forge_services/src/auth.rs)). The recipe set the key through `ANTHROPIC_API_KEY`, which Forge migrates into its credential store on first run.

Each file in [`observations/`](observations) has the command, the version, the endpoints, and a history of earlier runs. Where a non-provider host has a description, [`host-notes.json`](host-notes.json) says where it was read: a file in the tool's repository, its documentation, or `path` when the request path itself says it.

## Off-switch runs

Some of these tools send usage data by default and name a setting that turns it off. For those, the probe is run again with that setting (the recipe's `off_switch`) and the result is filed under `off-switch/`: for each host the setting is meant to silence, whether the tool contacted it anyway. Start one with `gh workflow run Probe -f off_switch=true`.

| Tool | Setting | Result | Runs |
|---|---|---|---|
| [anythingllm](off-switch/anythingllm.json) | `DISABLE_TELEMETRY=true` | `app.posthog.com` not contacted | 2 |
| [cline](off-switch/cline.json) | `CLINE_TELEMETRY_DISABLED=1` | `otel.cline.bot` not contacted | 2 |
| [codewhale](off-switch/codewhale.json) | `CODEWHALE_TELEMETRY=0` | `telemetry.codewhale.net` not contacted | 2 |
| [crush](off-switch/crush.json) | `CRUSH_DISABLE_METRICS=1` | `data.charm.land` not contacted | 2 |
| [forge](off-switch/forge.json) | `FORGE_TRACKER=false` (not documented as an off switch) | `us.i.posthog.com` **still contacted** | 2 |
| [gemini-cli](off-switch/gemini-cli.json) | `privacy.usageStatisticsEnabled: false in ~/.gemini/settings.json` | `play.googleapis.com` not contacted | 2 |
| [kilo-code](off-switch/kilo-code.json) | `KILO_TELEMETRY_LEVEL=off` | `us.i.posthog.com` not contacted | 2 |
| [letta](off-switch/letta.json) | `LETTA_CODE_TELEM=0` | `api.letta.com` not contacted | 2 |
| [mem0](off-switch/mem0.json) | `MEM0_TELEMETRY=false` | `us.i.posthog.com` not contacted | 2 |
| [open-interpreter](off-switch/open-interpreter.json) | `enabled = false under [analytics] in ~/.openinterpreter/config.toml` | `ab.chatgpt.com` not contacted | 1 |
| [promptfoo](off-switch/promptfoo.json) | `PROMPTFOO_DISABLE_TELEMETRY=1` | `a.promptfoo.app` not contacted; `r.promptfoo.app` **still contacted** | 2 |
| [qwen-code](off-switch/qwen-code.json) | `QWEN_USAGE_STATISTICS_ENABLED=false` | `gb4w8c3ygj-default-sea.rum.aliyuncs.com` not contacted | 2 |

Two are not a clean stop. Forge documents no off switch; `FORGE_TRACKER=false` is described in its README as leaving identifying details out of telemetry events, and the connection remained (it could not be read, so what it carried is not known). promptfoo, with its switch set, sends one event named "telemetry disabled", which is in its source (`src/telemetry.ts`).

## Layout

| Path | What it is |
|---|---|
| [`recipes.json`](recipes.json) | One entry per tool: how to install it, the one command to run, and which key variable to set |
| [`host-notes.json`](host-notes.json) | Hand-written descriptions of non-provider hosts, with sources |
| [`probe/probe.sh`](probe/probe.sh) | Sets up the user, the firewall and the proxy, then runs one recipe |
| [`probe/addon.py`](probe/addon.py) | The mitmproxy addon that notes each request and where a key appears |
| [`probe/summarize.mjs`](probe/summarize.mjs) | Turns one run's raw log into an observation |
| [`probe/collect.mjs`](probe/collect.mjs) | Files observations and keeps their history |
| [`.github/workflows/probe.yml`](.github/workflows/probe.yml) | Runs it all: one job per tool, then one job that files the results |

## Add or correct a recipe

Maintainers and users are welcome to send a pull request.

- **Your tool is missing.** Add an entry to `recipes.json` with `slug`, `install`, `version`, `run`, `key_env`, `key_shape` (`openai`, `anthropic` or `google`) and `expect` (the host the key should reach). The `run` command must finish on its own with no prompt.
- **A recipe is wrong for your tool.** Fix the command. If the tool needs a setting to pick a provider, put it in `env`.
- **A host description is wrong or missing.** Edit `host-notes.json` and give a source.
- **You disagree with a result.** Open an issue. The run log is linked from the observation.

Recipes run arbitrary install commands, so the workflow does not run on pull requests. A maintainer of this repository reads the change and starts the run by hand.

## Run it yourself

Fork the repository, open the Actions tab, and start the **Probe** workflow with the slugs you want. To run a recipe on your own Linux machine, read `probe/probe.sh` first: it creates a user, changes firewall rules and installs a certificate authority, so use a disposable VM.

## Safety of the design

The jobs that run third-party tools have read-only access to this repository and no secrets. The job that writes results runs none of that software; it only reads the JSON the proxy produced, and rejects anything that is not a well-formed observation for a known recipe.

## License

The code (the probe scripts, the recipes and the workflow) is MIT. See [LICENSE](LICENSE).

The results (everything in `observations/` and `off-switch/`, `host-notes.json` and the table above) are [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). See [LICENSE-DATA](LICENSE-DATA). You can reuse them for any purpose if you credit BYOAIK and link to the record you used.
