// Page Assist, the Chrome extension, loaded into Chromium: open its settings at
// OpenAI Compatible API, add a provider, choose OpenAI, type the key, save. The
// extension then asks the provider for its model list.
import { runExtension, describe, log, KEY } from "./drive.mjs";

await runExtension("/ext", async (page, id) => {
  await page.goto(`chrome-extension://${id}/options.html#/settings/openai`);
  await page.waitForTimeout(5000);
  await page.getByRole("button", { name: "Add Provider" }).first().click({ timeout: 15000 });
  const dialog = page.getByRole("dialog");
  await dialog.locator(".ant-select").first().click();
  await page.keyboard.type("OpenAI");
  await page.locator('.ant-select-dropdown [data-title="OpenAI"]').first().click({ timeout: 10000 });
  await dialog.getByPlaceholder("Enter API Key").fill(KEY);
  log("typed the key; base URL:", await dialog.getByPlaceholder("Enter base URL").inputValue());
  await dialog.getByRole("button", { name: "Save" }).click();
  log("pressed Save");
  await page.waitForTimeout(12000);
  await describe(page, "after saving");
});
