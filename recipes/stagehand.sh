#!/usr/bin/env bash
# Stagehand is a library that drives a browser with a model. A local headless
# browser opens example.com and is given one instruction, with OpenAI as the
# model.
set -u
cd "$HOME/stage"
cat > probe.mjs <<'JS'
import { Stagehand } from "@browserbasehq/stagehand";
const s = new Stagehand({ env: "LOCAL", model: "openai/gpt-4o-mini", modelName: "openai/gpt-4o-mini", modelClientOptions: { apiKey: process.env.OPENAI_API_KEY }, localBrowserLaunchOptions: { headless: true }, verbose: 0 });
console.log("methods:", Object.getOwnPropertyNames(Object.getPrototypeOf(s)).join(","));
try {
  await s.init();
  const page = s.page ?? s.context.pages()[0];
  await page.goto("https://example.com");
  await (s.act ? s.act("click the link on the page") : page.act("click the link on the page"));
} catch (e) { console.log(String(e).slice(0, 400)); }
try { await s.close(); } catch {}
process.exit(0);
JS
node probe.mjs 2>&1 | tail -n 30 | sed "s/$OPENAI_API_KEY/<test key>/g"
exit 0
