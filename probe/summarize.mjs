// Turns one probe run's raw logs into the observation that gets published.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const [slug, flowsFile, refusedFile, exitCode, version] = process.argv.slice(2);
const here = path.dirname(fileURLToPath(import.meta.url));
const recipe = JSON.parse(fs.readFileSync(path.join(here, "..", "recipes.json"), "utf8")).recipes.find((r) => r.slug === slug);
const lines = fs.readFileSync(flowsFile, "utf8").split("\n").filter(Boolean).map((l) => JSON.parse(l));

const hosts = new Map();
// Google hands out its downloads from a different numbered server each time.
const host = (h) => hostNamed(/^(redirector|r+\d+---sn-[a-z0-9-]+)\.gvt1\.com$/.test(h) ? "gvt1.com" : h);
const hostNamed = (h) => hosts.get(h) ?? hosts.set(h, { host: h, requests: 0, got_key: false, key_in: new Set(), fingerprints: new Set(), statuses: new Set(), paths: new Map(), read: true }).get(h);
for (const l of lines) {
  if (!l.host) continue;
  const h = host(l.host);
  if (l.t === "request") {
    h.requests++;
    // Which endpoints were called, and which of those carried the key.
    const p = `${l.method} ${l.path}`;
    h.paths.set(p, (h.paths.get(p) ?? false) || l.keys.length > 0);
    (l.fingerprints || []).forEach((f) => h.fingerprints.add(f));
    for (const k of l.keys) { h.got_key = true; k.where.forEach((w) => h.key_in.add(w)); }
  } else if (l.t === "response") h.statuses.add(l.status);
  else if (l.t === "tls_refused") h.refusedTls = true;
}
// A host counts as unread only if nothing sent to it could be read: a browser
// drops some connections it opened early without that hiding anything.
for (const h of hosts.values()) if (h.refusedTls && h.requests === 0) h.read = false;
const all = [...hosts.values()].map((h) => ({ ...h, key_in: [...h.key_in].sort(), fingerprints: [...h.fingerprints].sort(), statuses: [...h.statuses].sort(), paths: [...h.paths.entries()].slice(0, 12).map(([path, with_key]) => ({ path, with_key })) }));

// Connections the firewall refused: other ports, UDP, IPv6.
const refused = new Map();
for (const l of fs.existsSync(refusedFile) ? fs.readFileSync(refusedFile, "utf8").split("\n") : []) {
  const dst = /DST=(\S+)/.exec(l)?.[1];
  if (!dst) continue;
  const key = `${dst} ${/PROTO=(\S+)/.exec(l)?.[1] ?? "?"} ${/DPT=(\d+)/.exec(l)?.[1] ?? ""}`.trim();
  refused.set(key, (refused.get(key) ?? 0) + 1);
}

const off = process.env.PROBE_OFF_SWITCH === "1" ? recipe.off_switch : null;

console.log(JSON.stringify({
  slug,
  ...(off ? { off_switch: { setting: off.setting ?? Object.entries(off.env ?? {}).map(([k, v]) => `${k}=${v}`).join(" "), stops: off.stops, ...(off.ports ? { ports: off.ports } : {}), partial: off.partial === true, says: off.says, source: off.source } } : {}),
  ran_at: new Date().toISOString().slice(0, 10),
  version: version || null,
  command: recipe.run,
  ...(recipe.desktop ? { desktop: true } : recipe.browser ? { browser: true } : {}),
  // Only when the browser reported the page it loaded.
  ...(recipe.page && fs.existsSync("run.log") && fs.readFileSync("run.log", "utf8").includes("[browser] page {") ? { page_opened: true } : {}),
  key_env: recipe.key_env,
  expected_host: recipe.expect,
  exit_code: Number(exitCode),
  key_hosts: all.filter((h) => h.got_key).map((h) => ({ host: h.host, requests: h.requests, key_in: h.key_in, ...(h.fingerprints.length ? { key_fingerprint: h.fingerprints } : {}), statuses: h.statuses, paths: h.paths })),
  other_hosts: all.filter((h) => !h.got_key && h.read).map((h) => ({ host: h.host, requests: h.requests, ...(h.fingerprints.length ? { key_fingerprint: h.fingerprints } : {}), paths: h.paths })),
  unread_hosts: all.filter((h) => !h.read).map((h) => h.host),
  refused: [...refused.entries()].map(([to, count]) => ({ to, count })),
  run_url: process.env.GITHUB_SERVER_URL ? `${process.env.GITHUB_SERVER_URL}/${process.env.GITHUB_REPOSITORY}/actions/runs/${process.env.GITHUB_RUN_ID}` : null,
}, null, 2));
