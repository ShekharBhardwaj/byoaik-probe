// Continue's VS Code extension: open its panel, type the key into its setup
// screen ("API Key", OpenAI), press Connect, then send one chat message.
import { run, describe, log, KEY } from "./drive.mjs";

// The panel is an extension page, two frames deep inside the editor's page.
const panel = async (page, selector, seconds = 60) => {
  for (let i = 0; i < seconds; i++) {
    for (const frame of page.frames()) {
      if (await frame.locator(selector).count().catch(() => 0)) return frame;
    }
    await page.waitForTimeout(1000);
  }
  throw new Error(`nothing in the editor matches ${selector}`);
};

await run("/?folder=/home/coder/project", async (page) => {
  await page.waitForSelector(".monaco-workbench", { timeout: 60000 });
  await page.waitForTimeout(12000);
  await page.locator('.activitybar [aria-label^="Continue"]').first().click({ timeout: 20000 });
  log("opened the Continue panel");
  const gui = await panel(page, "#openai_apiKey");
  await page.waitForTimeout(4000);
  await describe(gui, "setup screen");
  await gui.locator("#openai_apiKey").first().fill(KEY, { timeout: 15000 });
  await gui.locator("button", { hasText: "Connect" }).first().click({ timeout: 10000 });
  log("typed the key and pressed Connect");
  await page.waitForTimeout(8000);
  await gui.locator(".tiptap").first().click({ timeout: 10000 });
  await page.keyboard.type("Say hi");
  await page.keyboard.press("Enter");
  log("sent a message");
  await page.waitForTimeout(20000);
  await describe(gui, "after the message");
});
