// Files the results of a probe run into observations/<slug>.json.
//
//   node probe/collect.mjs <dir-of-run-outputs>
//
// A run in which the test key was never seen going anywhere proves nothing and
// is not recorded. Each observation keeps a short history of what earlier runs
// saw, so a reader can tell what held every time from what appeared once.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const OUT = path.join(root, "observations");
// Runs made with a tool's off switch set are kept apart, in off-switch/.
const OFF = path.join(root, "off-switch");
const NOTES = JSON.parse(fs.readFileSync(path.join(root, "host-notes.json"), "utf8"));
const RECIPES = new Set(JSON.parse(fs.readFileSync(path.join(root, "recipes.json"), "utf8")).recipes.map((r) => r.slug));
const HOST = /^[a-z0-9.-]{1,253}$/i;

function problem(o) {
  if (!o || typeof o.slug !== "string" || !RECIPES.has(o.slug)) return "no recipe with that slug";
  if (!/^\d{4}-\d{2}-\d{2}$/.test(o.ran_at || "")) return "malformed date";
  for (const h of [...o.key_hosts, ...o.other_hosts]) if (!HOST.test(h.host || "")) return `bad host ${h.host}`;
  for (const h of o.unread_hosts) if (!HOST.test(h || "")) return `bad host ${h}`;
  if (!o.key_hosts.length) return "the key was not seen going anywhere";
  return null;
}

const names = (list) => list.map((h) => (typeof h === "string" ? h : h.host)).sort();
const summary = (o) => ({ ran_at: o.ran_at, version: o.version, run_url: o.run_url ?? null, key_hosts: names(o.key_hosts), other_hosts: names(o.other_hosts), unread_hosts: names(o.unread_hosts) });
const noted = (slug) => (h) => {
  const entry = typeof h === "string" ? { host: h } : h;
  const note = NOTES[slug]?.[entry.host];
  return note ? { ...entry, what: note.what, what_source: note.source } : entry;
};

// For each host the setting is meant to silence: was it contacted anyway?
// "host /path" narrows that to one endpoint on a host used for other things too.
function fileOff(o) {
  fs.mkdirSync(OFF, { recursive: true });
  const seen = [...o.key_hosts, ...o.other_hosts, ...o.unread_hosts.map((h) => ({ host: h, paths: [] }))];
  const results = o.off_switch.stops.map((stop) => {
    const [host, prefix] = stop.split(" ");
    const hit = seen.find((h) => h.host === host && (!prefix || h.paths.some((p) => p.path.split(" ")[1].startsWith(prefix))));
    // A service on a port the probe blocks shows up as refused, not as a host.
    const port = o.off_switch.ports?.[host];
    const tried = port && o.refused.some((x) => x.to.endsWith(` ${port}`));
    return { host, ...(prefix ? { path: prefix } : {}), still_contacted: Boolean(hit || tried) };
  });
  const file = path.join(OFF, `${o.slug}.json`);
  const prev = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, "utf8")) : null;
  const history = [...(prev?.history ?? []), { ...summary(o), results }].slice(-12);
  const record = { ...o, results, key_hosts: o.key_hosts.map(noted(o.slug)), other_hosts: o.other_hosts.map(noted(o.slug)), unread_hosts: o.unread_hosts.map(noted(o.slug)), history };
  fs.writeFileSync(file, JSON.stringify(record, null, 2) + "\n");
  console.log(`filed off-switch run for ${o.slug}: ${results.map((r) => `${r.host} ${r.still_contacted ? "still contacted" : "not contacted"}`).join(", ")}`);
}

const dir = process.argv[2];
if (!dir) { console.error("usage: node probe/collect.mjs <dir>"); process.exit(1); }
fs.mkdirSync(OUT, { recursive: true });
let filed = 0;
for (const f of fs.readdirSync(dir, { recursive: true }).filter((f) => String(f).endsWith(".json"))) {
  const o = JSON.parse(fs.readFileSync(path.join(dir, String(f)), "utf8"));
  const why = problem(o);
  if (why) { console.warn(`skip ${o?.slug ?? f}: ${why}`); continue; }
  if (o.off_switch) { fileOff(o); filed++; continue; }
  const file = path.join(OUT, `${o.slug}.json`);
  const prev = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, "utf8")) : null;
  const history = [...(prev?.history ?? []), summary(o)].slice(-12);
  const record = { ...o, key_hosts: o.key_hosts.map(noted(o.slug)), other_hosts: o.other_hosts.map(noted(o.slug)), unread_hosts: o.unread_hosts.map(noted(o.slug)), history };
  fs.writeFileSync(file, JSON.stringify(record, null, 2) + "\n");
  filed++;
  console.log(`filed ${o.slug} (${history.length} run${history.length > 1 ? "s" : ""} on record)`);
}
console.log(`${filed} observation(s) filed.`);
