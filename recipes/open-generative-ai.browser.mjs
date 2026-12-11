// Open Generative AI in a browser: paste the Muapi key where the first screen
// asks for it, press Get Started, then type a prompt and ask for one image.
import { run, describe, log, KEY } from "./drive.mjs";

await run("/", async (page) => {
  const field = page.locator('input[type="password"]').first();
  await field.waitFor({ timeout: 30000 });
  await field.fill(KEY);
  await page.getByRole("button", { name: "Get Started" }).click();
  log("typed the key and pressed Get Started");
  await page.waitForTimeout(8000);
  await describe(page, "after the key");
  const prompt = page.locator("textarea").first();
  await prompt.waitFor({ timeout: 20000 });
  await prompt.fill("A red apple on a white table");
  await page.getByRole("button", { name: /generate/i }).first().click({ timeout: 10000 });
  log("asked for one image");
  await page.waitForTimeout(15000);
  await describe(page, "after asking");
});
