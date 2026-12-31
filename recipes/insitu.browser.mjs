// Insitu, driven the way a person would use it: close the first-run tour,
// switch from the maker's own credits to "custom API", choose OpenAI, type the
// key, save, press the app's own connection test, then import a short text,
// which the app reads through and translates with that key.
//
// Chromium's certificate check is off so the probe can read the traffic, and
// QUIC is off because the probe only reads TCP. Nothing else is changed. The
// file window belongs to the system, not to the app, so it is answered for it.
import fs from "node:fs";
import { _electron } from "playwright";
import { KEY, describe, log } from "./drive.mjs";

const app = await _electron.launch({
  executablePath: "/app/insitu",
  args: ["--no-sandbox", "--ignore-certificate-errors", "--disable-quic"],
  timeout: 60000,
});
const page = await app.firstWindow({ timeout: 60000 });
page.on("pageerror", (e) => log("page error:", String(e).slice(0, 200)));
let n = 0;
const shot = async () => { if (fs.existsSync("/shots")) await page.screenshot({ path: `/shots/${++n}.png` }).catch(() => {}); };
const press = async (text, where = page) => {
  await where.locator("button, [role=button], a", { hasText: text }).first().click({ timeout: 15000 });
  log("pressed", String(text));
  await page.waitForTimeout(2000);
};

try {
  log("version", await app.evaluate(({ app }) => app.getVersion()));
  // The app looks for updates five seconds after it starts.
  await page.waitForTimeout(12000);
  await shot();
  await page.keyboard.press("Escape");
  await page.waitForTimeout(2000);
  await describe(page, "start");
  await page.locator('[aria-label*="设置"], [title*="设置"], button:has-text("设置")').first().click({ timeout: 15000 });
  await page.waitForTimeout(2000);
  await shot();
  await press("账号与积分");
  await press("自定义 API");
  await shot();
  await press("AI 模型与翻译");
  await press(/^\s*OpenAI\s*$/);
  await page.locator('input[type="password"]').first().fill(KEY, { timeout: 15000 });
  log("typed the key");
  await press("保存配置");
  await shot();
  await press("测试连接");
  await page.waitForTimeout(12000);
  await shot();
  log("the app says:", await page.locator(".result").allInnerTexts());

  fs.writeFileSync("/tmp/short.md", "# A short note\n\nThe quick brown fox jumps over the lazy dog. It then rests in the shade of an old tree.\n\nThis second paragraph is here so that there is something to translate.\n");
  await app.evaluate(({ dialog }) => { dialog.showOpenDialog = async () => ({ canceled: false, filePaths: ["/tmp/short.md"] }); });
  await page.locator('[aria-label*="书架"], [title*="书架"], button:has-text("书架")').first().click({ timeout: 15000 });
  await page.waitForTimeout(2000);
  await press("导入文档");
  await page.waitForTimeout(30000);
  await shot();
  await describe(page, "after the import");
} catch (e) {
  log("FAILED:", String(e).slice(0, 500));
  await shot();
  await describe(page, "at failure").catch(() => {});
  process.exitCode = 1;
} finally {
  await app.close().catch(() => {});
}
