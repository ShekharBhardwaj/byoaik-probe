// big-AGI in a browser: the model setup opens by itself on a first visit. Type
// the key into its OpenAI field and press Save, which asks the provider for its
// model list.
import { run, describe, log, KEY } from "./drive.mjs";

await run("/", async (page) => {
  await page.waitForTimeout(8000);
  await describe(page, "first visit");
  const field = page.locator('input[name="input-key-openai-key"]').first();
  await field.waitFor({ timeout: 20000 });
  await field.fill(KEY);
  log("typed the key into the OpenAI field");
  await page.getByRole("button", { name: "Save", exact: true }).first().click();
  log("pressed Save");
  await page.waitForTimeout(15000);
  await describe(page, "after saving");
});
