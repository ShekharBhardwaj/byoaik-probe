// KISS Translator, the Chrome extension, loaded into Chromium: open its
// settings page at Service configuration, choose OpenAI, type the key into the
// Key field, save, then press Run test, which asks the service to translate a
// short text.
import { runExtension, log, KEY } from "./drive.mjs";

await runExtension("/ext", async (page, id) => {
  await page.goto(`chrome-extension://${id}/options.html#/apis`);
  await page.waitForTimeout(5000);
  await page.getByText("OpenAI", { exact: true }).first().click({ timeout: 10000 });
  const key = page.locator('textarea[name="key"]');
  await key.waitFor({ timeout: 15000 });
  // The field shows dots and is read-only until it is clicked, as for a person.
  await key.click();
  await page.keyboard.insertText(KEY);
  await page.getByRole("button", { name: "Save", exact: true }).first().click();
  log("typed the key into the OpenAI entry and saved; URL field:", await page.locator('input[name="url"]').inputValue());
  await page.waitForTimeout(3000);
  // Open the entry again from a fresh page, so the test uses what was saved.
  await page.reload();
  await page.waitForTimeout(5000);
  await page.getByText("OpenAI", { exact: true }).first().click({ timeout: 10000 });
  await page.waitForTimeout(2000);
  const tail = async (label) => log(label, (await page.locator("body").innerText()).replace(/\s+/g, " ").replace(/^.*Capability test/, "").slice(0, 900));
  await page.getByRole("button", { name: "Quick translation test" }).first().click();
  log("pressed Quick translation test");
  await page.waitForTimeout(12000);
  await tail("after quick test:");
  await page.getByRole("button", { name: "Run test" }).first().click();
  await page.waitForTimeout(10000);
  await tail("after run test:");
  log("alerts:", JSON.stringify(await page.evaluate(() => [...document.querySelectorAll("[role=alert], .MuiSnackbar-root, .MuiAlert-root")].map((e) => e.innerText.slice(0, 200)))));
  log("buttons now:", JSON.stringify(await page.evaluate(() => [...document.querySelectorAll("button")].map((e) => (e.innerText || "").trim().slice(0, 30)).filter(Boolean).slice(-14))));
});
