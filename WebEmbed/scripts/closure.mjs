import fs from "fs"; import path from "path";
const root = process.argv[2]; const entries = process.argv.slice(3);
const seen = new Set(); const external = new Set(); const assets = new Set();
const exts = ["", ".ts", ".js", ".vue", "/index.ts", "/index.js"];
function resolve(spec) {
  const base = path.join(root, spec.replace(/^~\//, "").replace(/\?.*$/, ""));
  for (const e of exts) if (fs.existsSync(base + e) && fs.statSync(base + e).isFile()) return base + e;
  return null;
}
function visit(file) {
  if (seen.has(file)) return; seen.add(file);
  const src = fs.readFileSync(file, "utf8");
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
