// KISS Translator, the Chrome extension, loaded into Chromium: open its
// settings page, type the key into the OpenAI entry, press its Test button.
import fs from "node:fs";
import { runExtension, describe, log, KEY } from "./drive.mjs";

const manifest = JSON.parse(fs.readFileSync("/ext/manifest.json", "utf8"));
log("manifest", JSON.stringify({ v: manifest.manifest_version, version: manifest.version, options: manifest.options_ui?.page ?? manifest.options_page, popup: manifest.action?.default_popup }));
await runExtension("/ext", async (page, id) => {
  await page.goto(`chrome-extension://${id}/${manifest.options_ui?.page ?? manifest.options_page ?? "options.html"}`);
  await page.waitForTimeout(5000);
  await describe(page, "settings");
});
