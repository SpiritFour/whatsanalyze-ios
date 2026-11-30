import fs from "fs"; import path from "path";
const root = process.argv[2]; const entries = process.argv.slice(3);
// Files the app replaces with its own stand-ins (src/shims): not followed,
// so what only they import (the website's upload box, landing sections) is
// not copied either. Space-separated paths, as in sync-web.sh.
const except = new Set((process.env.CLOSURE_EXCEPT ?? "").split(/\s+/).filter(Boolean).map((f) => path.join(root, f)));
const seen = new Set(); const external = new Set(); const assets = new Set();
const exts = ["", ".ts", ".js", ".vue", "/index.ts", "/index.js"];
function resolve(spec) {
  const base = path.join(root, spec.replace(/^~\//, "").replace(/\?.*$/, ""));
  for (const e of exts) if (fs.existsSync(base + e) && fs.statSync(base + e).isFile()) return base + e;
  return null;
}
// Nuxt auto-imports components by path: components/wrapped/Stories/Cover.vue
// is <WrappedStoriesCover>. Templates name them without an import.
const componentIndex = new Map();
function indexComponents(dir, prefix = []) {
  const full = path.join(root, dir);
  if (!fs.existsSync(full)) return;
  for (const entry of fs.readdirSync(full, { withFileTypes: true })) {
    const pascal = entry.name.replace(/\.vue$/, "").split(/[-_]/).map((p) => p[0].toUpperCase() + p.slice(1)).join("");
    if (entry.isDirectory()) indexComponents(path.join(dir, entry.name), [...prefix, pascal]);
    else if (entry.name.endsWith(".vue")) {
      // Nuxt drops a file-name prefix that repeats the folder name.
      const parts = [...prefix];
      const name = parts.length && pascal.startsWith(parts[parts.length - 1]) ? [...parts.slice(0, -1), pascal] : [...parts, pascal];
      componentIndex.set(name.join(""), path.join(root, dir, entry.name));
    }
  }
}
indexComponents("components");

function visit(file) {
  if (seen.has(file) || except.has(file)) return; seen.add(file);
  const src = fs.readFileSync(file, "utf8");
  // Files from the site's static/ folder, referenced by absolute path.
  for (const m of src.matchAll(/["'(`]\/([\w./-]+\.(?:png|jpe?g|svg|webp|gif|mp3|json))/g)) {
    const candidate = path.join("static", m[1]);
    if (fs.existsSync(path.join(root, candidate))) assets.add(candidate);
  }
  if (file.endsWith(".vue")) {
    for (const m of src.matchAll(/<([A-Z][A-Za-z0-9]+)/g)) {
      const target = componentIndex.get(m[1]);
      if (target) visit(target);
    }
  }
  for (const m of src.matchAll(/(?:import|export)[^"'`]*?from\s*["']([^"']+)["']|import\(\s*["']([^"']+)["']\s*\)|import\s+["']([^"']+)["']/g)) {
    const spec = m[1] || m[2] || m[3];
    if (spec.startsWith("~/") || spec.startsWith("./") || spec.startsWith("../")) {
      const s = spec.startsWith("~/") ? spec : "~/" + path.relative(root, path.resolve(path.dirname(file), spec));
      const r = resolve(s);
      if (!r) { console.error("unresolved", spec, "in", file); continue; }
      if (/\.(ts|js|vue|mjs)$/.test(r)) visit(r); else assets.add(path.relative(root, r));
    } else external.add(spec.split("/").slice(0, spec.startsWith("@") ? 2 : 1).join("/"));
  }
}
for (const e of entries) visit(path.join(root, e));
console.log("FILES"); [...seen].map(f => path.relative(root, f)).sort().forEach(f => console.log(" ", f));
console.log("ASSETS"); [...assets].sort().forEach(f => console.log(" ", f));
console.log("EXTERNAL", [...external].sort().join(" "));
