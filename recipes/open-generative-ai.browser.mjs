// Open Generative AI in a browser: type the Muapi key where the page asks for
// it, then ask for one image.
import { run, describe, log, KEY } from "./drive.mjs";

await run("/", async (page) => {
  await page.waitForTimeout(8000);
  await describe(page, "first screen");
});
