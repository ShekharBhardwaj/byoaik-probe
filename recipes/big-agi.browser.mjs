// big-AGI in a browser: a first visit asks about models. Answer "I have a key", type
// the key into its OpenAI field and press Save, which asks the provider for its
// model list.
import { run, describe, log, KEY } from "./drive.mjs";

await run("/", async (page) => {
  await page.waitForTimeout(8000);
  await describe(page, "first visit");
  await page.getByRole("button", { name: "I have a key" }).click({ timeout: 10000 });
  log("pressed: I have a key");
  await page.waitForTimeout(3000);
  await describe(page, "model setup");
  const field = page.locator('input[name="input-key-openai-key"]').first();
  await field.waitFor({ timeout: 20000 });
  await field.fill(KEY);
  log("typed the key into the OpenAI field");
  await page.getByRole("button", { name: "Save", exact: true }).first().click();
  log("pressed Save");
  await page.waitForTimeout(15000);
  await describe(page, "after saving");
});
