// KISS Translator, the Chrome extension, loaded into Chromium: open its
// settings page, type the key into the OpenAI entry, press its Test button.
import { runExtension, describe, log, KEY } from "./drive.mjs";

await runExtension("/ext", async (page, id) => {
  await page.goto(`chrome-extension://${id}/options.html#/apis`);
  await page.waitForTimeout(5000);
  const text = async (label) => log(label, (await page.locator("body").innerText()).replace(/\s+/g, " ").replace(/^.*?Logs and diagnostics About/, "").slice(0, 2500));
  await text("services page:");
  log("buttons:", JSON.stringify(await page.evaluate(() => [...document.querySelectorAll("main button, main [role=button], main [role=tab], main a")].map((e) => (e.innerText || e.getAttribute("aria-label") || "").trim().slice(0, 30)).filter(Boolean).slice(0, 120))));
  await page.getByText("OpenAI", { exact: true }).first().click({ timeout: 10000 });
  await page.waitForTimeout(3000);
  await text("after clicking OpenAI:");
  await describe(page, "openai entry");
});
