#!/usr/bin/env bash
# Crawl4AI uses a model only when asked to extract with one. One page
# (example.com) is crawled with its LLM extraction strategy set to OpenAI.
set -u
cat > "$HOME/probe_crawl.py" <<'PY'
import asyncio, os
from crawl4ai import AsyncWebCrawler, CrawlerRunConfig, LLMConfig, LLMExtractionStrategy

async def main():
    strategy = LLMExtractionStrategy(
        llm_config=LLMConfig(provider="openai/gpt-4o-mini", api_token=os.environ["OPENAI_API_KEY"]),
        instruction="Summarise the page in one sentence.",
    )
    async with AsyncWebCrawler() as crawler:
        await crawler.arun("https://example.com", config=CrawlerRunConfig(extraction_strategy=strategy))

asyncio.run(main())
PY
"$HOME/venv/bin/python" "$HOME/probe_crawl.py" 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
