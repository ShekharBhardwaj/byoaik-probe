// Opens the app's page in Chromium for a recipe's browser steps.
//
// The page is loaded from the app's container by name (http://app:3000), which
// a browser does not count as a secure origin, so that one origin is marked as
// trusted: some apps need it for storage or crypto. The probe's certificate is
// accepted so the proxy can read what the page sends. QUIC is off because the
// probe only reads TCP. Nothing else about the browser is changed.
import { chromium } from "playwright";

export const APP = process.env.APP;
export const KEY = process.env.PROBE_KEY;
const hide = (s) => String(s).split(KEY).join("<test key>");
export const log = (...a) => console.log("[browser]", ...a.map(hide));

export async function open(path = "/") {
  const browser = await chromium.launch({ args: [`--unsafely-treat-insecure-origin-as-secure=${new URL(APP).origin}`, "--disable-quic", "--ignore-certificate-errors"] });
  const context = await browser.newContext({ ignoreHTTPSErrors: true, viewport: { width: 1280, height: 900 } });
  const page = await context.newPage();
  page.on("pageerror", (e) => log("page error:", String(e).slice(0, 200)));
  page.on("requestfailed", (r) => log("request failed:", r.method(), r.url().slice(0, 120), r.failure()?.errorText ?? ""));
  await page.goto(APP + path, { waitUntil: "domcontentloaded", timeout: 60000 });
  return { browser, context, page };
}

// What is on the page, for the run log: the fields and buttons a person would see.
export async function describe(page, label = "page") {
  const d = await page.evaluate(() => ({
    url: location.href,
    inputs: [...document.querySelectorAll("input, textarea, select, [contenteditable=true]")].slice(0, 40).map((e) => `${e.tagName.toLowerCase()}[type=${e.type || ""} name=${e.name || ""} id=${e.id || ""} aria=${e.getAttribute("aria-label") || ""} ph=${e.placeholder || ""}]`),
    buttons: [...document.querySelectorAll("button, [role=button], a")].slice(0, 60).map((e) => (e.innerText || e.getAttribute("aria-label") || e.title || "").trim().slice(0, 40)).filter(Boolean),
    text: document.body.innerText.replace(/\s+/g, " ").slice(0, 500),
  }));
  log(label, JSON.stringify(d));
}

// Runs the steps, and on failure says what the page looked like.
export async function run(path, steps) {
  const { browser, page } = await open(path);
  try {
    await steps(page);
  } catch (e) {
    log("FAILED:", String(e).slice(0, 400));
    await describe(page, "at failure").catch(() => {});
    process.exitCode = 1;
  } finally {
    await browser.close();
  }
}

// Loads an unpacked browser extension into Chromium and runs the steps against
// it. Extensions need the full browser and a profile directory, so this uses
// Chromium's own headless mode. The steps get a page and the extension's id,
// from which its own pages (chrome-extension://<id>/...) can be opened.
export async function runExtension(dir, steps) {
  const context = await chromium.launchPersistentContext("/tmp/probe-profile", {
    channel: "chromium",
    headless: true,
    ignoreHTTPSErrors: true,
    locale: "en-US",
    viewport: { width: 1280, height: 900 },
    args: [`--disable-extensions-except=${dir}`, `--load-extension=${dir}`, "--disable-quic", "--ignore-certificate-errors"],
  });
  try {
    const worker = context.serviceWorkers()[0] ?? context.backgroundPages()[0] ?? (await Promise.race([context.waitForEvent("serviceworker", { timeout: 30000 }), context.waitForEvent("backgroundpage", { timeout: 30000 })]));
    const id = worker.url().split("/")[2];
    log("extension loaded, id", id);
    const page = await context.newPage();
    page.on("pageerror", (e) => log("page error:", String(e).slice(0, 200)));
    // With PROBE_DEBUG set, the extension's own console is copied to the run log.
    if (process.env.PROBE_DEBUG) {
      page.on("console", (m) => log("console:", m.type(), m.text().slice(0, 300)));
      if (worker.on) worker.on("console", (m) => log("worker console:", m.type(), m.text().slice(0, 300)));
    }
    try {
      await steps(page, id, context);
    } catch (e) {
      log("FAILED:", String(e).slice(0, 400));
      await describe(page, "at failure").catch(() => {});
      process.exitCode = 1;
    }
  } finally {
    await context.close();
  }
}
