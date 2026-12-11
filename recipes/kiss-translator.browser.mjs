// KISS Translator, the Chrome extension, loaded into Chromium: open its
// settings page, type the key into the OpenAI entry, press its Test button.
import fs from "node:fs";
import { runExtension, describe, log, KEY } from "./drive.mjs";

const manifest = JSON.parse(fs.readFileSync("/ext/manifest.json", "utf8"));
log("manifest", JSON.stringify({ v: manifest.manifest_version, version: manifest.version, options: manifest.options_ui?.page ?? manifest.options_page, popup: manifest.action?.default_popup }));
await runExtension("/ext", async (page, id) => {
  await page.goto(`chrome-extension://${id}/${manifest.options_ui?.page ?? manifest.options_page ?? "options.html"}`);
  await page.waitForTimeout(5000);
  await page.getByRole("button", { name: "Service configuration" }).first().click();
  await page.waitForTimeout(3000);
  await describe(page, "services");
  log("service text", (await page.locator("main").first().innerText().catch(() => "")).replace(/\s+/g, " ").slice(0, 1500));
  await page.getByText("OpenAI", { exact: true }).first().click({ timeout: 10000 });
  await page.waitForTimeout(3000);
  await describe(page, "openai entry");
  log("entry text", (await page.locator("main").first().innerText().catch(() => "")).replace(/\s+/g, " ").slice(0, 2500));
});
