// AIRI's web app in a browser: close the announcements, choose "Setup with your
// provider" in the first-run window, choose OpenAI, type the key, press Next,
// which checks the key with the provider.
import { run, describe, log, KEY } from "./drive.mjs";

const press = async (page, text) => {
  await page.locator("button", { hasText: text }).filter({ visible: true }).last().click({ timeout: 10000 });
  log("pressed", String(text));
  await page.waitForTimeout(3000);
};

await run("/", async (page) => {
  await page.waitForTimeout(12000);
  await page.locator('button[aria-label="Close announcements"], button[title="Close announcements"]').first().click({ timeout: 8000 }).catch(() => log("no announcements to close"));
  await page.waitForTimeout(1500);
  await press(page, "Setup with your provider");
  await describe(page, "providers");
  await page.locator('label:has(input[value="openai"]), label[for="openai"], #openai').first().click({ timeout: 10000 });
  log("chose OpenAI");
  await press(page, /^\s*Next\s*$/);
  const key = page.locator('input[type="password"]').first();
  await key.fill(KEY, { timeout: 10000 });
  log("typed the key");
  await press(page, /^\s*Next\s*$/);
  await page.waitForTimeout(12000);
  await describe(page, "after the key");
});
