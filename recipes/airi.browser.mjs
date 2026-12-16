// AIRI's web app in a browser: choose "Setup with your
// provider" in the first-run window, choose OpenAI, type the key, press Next,
// which checks the key with the provider.
import { run, describe, log, KEY } from "./drive.mjs";

const press = async (page, text) => {
  // The announcements window can lie over the first-run one, so the button is
  // pressed directly rather than at its place on the screen.
  await page.locator("button", { hasText: text }).last().dispatchEvent("click", {}, { timeout: 10000 });
  log("pressed", String(text));
  await page.waitForTimeout(3000);
};

await run("/", async (page) => {
  await page.waitForTimeout(12000);
  await press(page, "Setup with your provider");
  await describe(page, "providers");
  await page.locator('label:has(input[value="openai"]), label[for="openai"], #openai').first().dispatchEvent("click", {}, { timeout: 10000 });
  log("chose OpenAI");
  await press(page, /^\s*Next\s*$/);
  const key = page.locator('input[type="password"]').first();
  await key.fill(KEY, { timeout: 10000 });
  log("typed the key");
  await press(page, /^\s*Next\s*$/);
  await page.waitForTimeout(12000);
  await describe(page, "after the key");
});
