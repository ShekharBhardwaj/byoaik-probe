// AIRI's web app in a browser: go through its first-run setup, choose OpenAI,
// type the key, press Next, which checks the key with the provider.
import { run, describe, log, KEY } from "./drive.mjs";

await run("/", async (page) => {
  await page.waitForTimeout(15000);
  await describe(page, "first visit");
  const key = page.locator('input[type="password"]').first();
  for (let i = 0; i < 6 && !(await key.isVisible().catch(() => false)); i += 1) {
    const openai = page.locator('#openai, input[value="openai"]').first();
    if (await openai.count()) {
      await page.locator('label[for="openai"], label:has(input[value="openai"])').first().click({ timeout: 5000 }).catch(() => openai.click({ force: true }));
      log("chose OpenAI");
    }
    await page.getByRole("button", { name: /next|start|continue|set ?up|api key|own/i }).last().click({ timeout: 5000 }).catch((e) => log("no button:", String(e).slice(0, 120)));
    await page.waitForTimeout(3000);
    await describe(page, `step ${i + 1}`);
  }
  await key.fill(KEY, { timeout: 10000 });
  log("typed the key");
  await page.getByRole("button", { name: /next/i }).last().click({ timeout: 10000 });
  await page.waitForTimeout(15000);
  await describe(page, "after the key");
});
