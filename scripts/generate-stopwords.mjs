// Regenerates Packages/WhatsAnalyzeKit/Sources/ChatKit/Resources/stopwords.txt from the web app.
// node scripts/generate-stopwords.mjs <web>/utils/stopwords.js <stopwords-en.json> <stopwords-de.json> <out>
import fs from "fs";
const [src, en, de, out] = process.argv.slice(2);
const text = fs.readFileSync(src, "utf8");
const block = text.slice(text.indexOf("new Set(["), text.indexOf("]);"));
const hand = [...block.matchAll(/"([^"]+)"/g)].map((m) => m[1]);
const all = new Set([...JSON.parse(fs.readFileSync(en)), ...JSON.parse(fs.readFileSync(de)), ...hand].map((w) => w.toLowerCase()));
fs.writeFileSync(out, [...all].sort().join("\n") + "\n");
console.log(all.size);
