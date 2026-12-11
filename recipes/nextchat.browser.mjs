// NextChat in a browser: open Settings, tick Custom Endpoint (which is what
// shows the key field), type the key into the OpenAI API Key field, go to the
// chat, send one message. The endpoint itself is left as the app sets it.
import { run, describe, log, KEY } from "./drive.mjs";

await run("/#/settings", async (page) => {
  await page.waitForTimeout(4000);
  await page.locator('input[type="checkbox"][aria-label="Custom Endpoint"]').check({ timeout: 20000 });
  await page.waitForTimeout(1000);
  await describe(page, "settings");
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
