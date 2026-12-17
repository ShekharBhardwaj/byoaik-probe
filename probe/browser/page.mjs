// Opens an app's page once and waits, to see what the page itself loads. No key
// is typed and nothing is pressed.
import { run, describe } from "./drive.mjs";

await run("/", async (page) => {
  await page.waitForTimeout(20000);
  await describe(page, "page");
});
