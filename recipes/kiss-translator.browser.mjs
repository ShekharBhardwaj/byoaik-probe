// KISS Translator, the Chrome extension, loaded into Chromium: open its
// settings page at Service configuration, choose OpenAI, switch the entry on
// (it is off until configured), type the key into the Key field, save, then
// press Run test, which asks the service to translate a short text.
import { runExtension, log, KEY } from "./drive.mjs";

await runExtension("/ext", async (page, id) => {
  await page.goto(`chrome-extension://${id}/options.html#/apis`);
  await page.waitForTimeout(5000);
  await page.getByText("OpenAI", { exact: true }).first().click({ timeout: 10000 });
  const key = page.locator('textarea[name="key"]');
  await key.waitFor({ timeout: 15000 });
  const off = page.locator('input[name="isDisabled"]');
  log("entry was switched off:", await off.isChecked());
  await off.uncheck();
  // The field shows dots and is read-only until it is clicked, as for a person.
  await key.click();
  await page.keyboard.insertText(KEY);
  await page.getByRole("button", { name: "Save", exact: true }).first().click();
  log("typed the key into the OpenAI entry and saved; URL field:", await page.locator('input[name="url"]').inputValue());
  await page.waitForTimeout(3000);
  await page.getByRole("button", { name: "Run test" }).first().click();
  log("pressed Run test");
  await page.waitForTimeout(15000);
  log("result:", (await page.locator("body").innerText()).replace(/\s+/g, " ").replace(/^.*Capability test/, "").slice(0, 500));
});
