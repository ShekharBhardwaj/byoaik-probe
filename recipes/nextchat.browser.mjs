// NextChat in a browser: open Settings, type the key into the OpenAI API Key
// field, go to the chat, send one message.
import { run, describe, log, KEY } from "./drive.mjs";

await run("/#/settings", async (page) => {
  await page.waitForTimeout(4000);
  const field = page.locator('input[type="password"][aria-label*="API Key" i], input[type="password"][placeholder*="API Key" i]').first();
  await field.waitFor({ timeout: 20000 });
  await field.fill(KEY);
  log("typed the key into:", await field.getAttribute("aria-label"));
  await page.goto(page.url().replace(/#.*/, "#/chat"));
  const box = page.locator("#chat-input, textarea").first();
  await box.waitFor({ timeout: 20000 });
  await box.fill("Say hi");
  await box.press("Enter");
  log("sent one message");
  await page.waitForTimeout(15000);
  await describe(page, "after sending");
});
