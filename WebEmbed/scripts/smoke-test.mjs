// Renders the sample chat through the built bundle in headless Chromium, the
// way the app's web view does, and writes the PDFs next to this script.
//   node scripts/smoke-test.mjs [chat.txt] [outDir]
import { createServer } from "node:http";
import { readFile, writeFile } from "node:fs/promises";
import { extname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";
const { chromium } = createRequire(import.meta.url)(process.env.PLAYWRIGHT_PATH ?? "playwright");

const here = fileURLToPath(new URL("..", import.meta.url));
const root = resolve(here, "../App/Resources/WebEmbed");
const chatPath = process.argv[2] ?? resolve(here, "../App/Resources/sample-chat.txt");
const outDir = process.argv[3] ?? here;
const types = { ".html": "text/html", ".css": "text/css", ".js": "text/javascript", ".json": "application/json", ".ttf": "font/ttf", ".png": "image/png" };

const server = createServer(async (req, res) => {
  try {
    const pathname = decodeURIComponent(new URL(req.url, "http://x").pathname);
    // The app serves a chat's kept media under /media/<chat id>/ (WebEmbed.swift).
    const path = pathname.startsWith("/media/test/")
      ? join(here, "scripts/fixtures/media", pathname.slice("/media/test/".length))
      : join(root, pathname);
    res.writeHead(200, { "content-type": types[extname(path)] ?? "application/octet-stream" });
    res.end(await readFile(path));
  } catch {
    res.writeHead(404).end();
  }
}).listen(0);
const port = server.address().port;

const browser = await chromium.launch();
const page = await browser.newPage();
// As inside the app's web view: message handlers present, so the PDF is
// written on the page (no Worker), exactly the path the app takes.
await page.addInitScript(() => {
  window.webkit = { messageHandlers: { ready: { postMessage() {} }, progress: { postMessage() {} } } };
});
page.on("console", (m) => m.type() === "error" && console.log("console:", m.text()));
page.on("pageerror", (e) => console.log("pageerror:", e.message));
await page.goto(`http://127.0.0.1:${port}/pdf.html`);
await page.waitForFunction(() => window.WhatsAnalyzePDF);
const text = await readFile(chatPath, "utf8");

for (const [name, fullAccess, options] of [
  ["free", false, {}],
  ["full-romance", true, { style: "romance" }],
  ["no-analysis", false, { analysis: false }],
]) {
  const started = Date.now();
  const base64 = await page.evaluate(
    (request) => window.WhatsAnalyzePDF.render(request),
    { text, title: "Emma & Leo", locale: "en", fullAccess, options },
  );
  const bytes = Buffer.from(base64, "base64");
  await writeFile(join(outDir, `smoke-${name}.pdf`), bytes);
  const pages = (bytes.toString("latin1").match(/\/Type\s*\/Page[^s]/g) ?? []).length;
  // The analysis cards come in as JPEGs (AnalyticsCapture), as on the website.
  const cards = (bytes.toString("latin1").match(/\/DCTDecode/g) ?? []).length;
  console.log(`${name}: ${bytes.length} bytes, ${pages} pages, ${cards} card images, ${Date.now() - started} ms`);
  const wantsAnalysis = options.analysis !== false;
  if (pages < (wantsAnalysis ? 3 : 2)) {
    console.error(`${name}: expected a cover, analysis and chat pages`);
    process.exitCode = 1;
  }
  if (wantsAnalysis ? cards < 8 : cards > 0) {
    console.error(`${name}: expected ${wantsAnalysis ? "the analysis cards as images" : "no card images"}, found ${cards}`);
    process.exitCode = 1;
  }
}
// Media: a photo, a video's poster and a voice message kept with a chat.
{
  const lines = [
    "[13/09/2025, 10:00:00] Emma: \u200e<attached: 00000002-PHOTO-2025-09-13-10-00-00.jpg>",
    "[13/09/2025, 10:01:00] Leo: \u200e<attached: 00000003-VIDEO-2025-09-13-10-01-00.mp4>",
    "[13/09/2025, 10:02:00] Emma: \u200e<attached: 00000004-AUDIO-2025-09-13-10-02-00.opus>",
    "[13/09/2025, 10:03:00] Leo: nice",
  ].join("\n");
  const media = {
    base: `http://127.0.0.1:${port}/media/test/`,
    items: [
      { name: "00000002-PHOTO-2025-09-13-10-00-00.jpg", kind: "photo", file: "00000002-PHOTO-2025-09-13-10-00-00.jpg" },
      { name: "00000003-VIDEO-2025-09-13-10-01-00.mp4", kind: "video", file: "00000003-VIDEO-2025-09-13-10-01-00.mp4.jpg", duration: 12.4 },
      { name: "00000004-AUDIO-2025-09-13-10-02-00.opus", kind: "voice", file: "00000004-AUDIO-2025-09-13-10-02-00.opus" },
    ],
  };
  const base64 = await page.evaluate((request) => window.WhatsAnalyzePDF.render(request), {
    text: lines, title: "Emma & Leo", locale: "en", fullAccess: true, options: { analysis: false }, media,
  });
  const bytes = Buffer.from(base64, "base64");
  await writeFile(join(outDir, "smoke-media.pdf"), bytes);
  const pdf = bytes.toString("latin1");
  const images = (pdf.match(/\/Subtype\s*\/Image/g) ?? []).length;
  console.log(`media: ${bytes.length} bytes, ${images} images`);
  // The photo and the poster, at least (plus the voice message's icons).
  if (images < 2) process.exitCode = 1;
}

// The court transcript (court evidence / proof of relationship).
for (const [name, fullAccess] of [["court-free", false], ["court-full", true]]) {
  const base64 = await page.evaluate((request) => window.WhatsAnalyzePDF.renderCourt(request), { text, paper: "letter", fullAccess });
  const bytes = Buffer.from(base64, "base64");
  await writeFile(join(outDir, `smoke-${name}.pdf`), bytes);
  const pages = (bytes.toString("latin1").match(/\/Type\s*\/Page[^s]/g) ?? []).length;
  console.log(`${name}: ${bytes.length} bytes, ${pages} pages`);
  if (pages < 2) process.exitCode = 1;
}

// Wrapped: the web's story for the same chat, at iPhone size.
const phone = await browser.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 1 });
phone.on("pageerror", (e) => {
  console.log("wrapped pageerror:", e.message);
  process.exitCode = 1;
});
await phone.addInitScript(() => {
  window.events = [];
  window.webkit = { messageHandlers: {
    ready: { postMessage() {} }, close: { postMessage() {} },
    analytics: { postMessage(event) { window.events.push(event); } },
  } };
});
await phone.goto(`http://127.0.0.1:${port}/wrapped.html`);
await phone.waitForFunction(() => window.WhatsAnalyzeWrapped);
await phone.evaluate((request) => window.WhatsAnalyzeWrapped.show(request), {
  text, title: "Emma & Leo", locale: "en", isSample: true,
});
await phone.waitForSelector(".story-slide");
const slides = await phone.locator(".story-progress__track").count();
console.log(`wrapped: ${slides} slides`);
if (slides < 5) process.exitCode = 1;
// The site's analytics events reach the app's bridge (Telemetry.swift).
const events = await phone.evaluate(() => window.events.map((event) => event.name));
console.log(`wrapped analytics: ${[...new Set(events)].join(", ") || "none"}`);
if (!events.includes("story_slide_view")) process.exitCode = 1;
for (let index = 0; index < Math.min(slides, Number(process.env.SHOTS ?? 0)); index++) {
  await phone.waitForTimeout(1600);
  await phone.screenshot({ path: join(outDir, `smoke-wrapped-${String(index).padStart(2, "0")}.png`) });
  await phone.mouse.click(330, 500);
}

// Analytics: the web's results cards for the same chat, at iPhone size.
const results = await browser.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 2 });
results.on("pageerror", (e) => {
  console.log("analytics pageerror:", e.message);
  process.exitCode = 1;
});
results.on("console", (m) => m.type() === "error" && console.log("analytics console:", m.text()));
await results.addInitScript(() => {
  window.rendered = false;
  window.webkit = { messageHandlers: { ready: { postMessage() {} }, rendered: { postMessage() { window.rendered = true; } }, share: { postMessage() {} } } };
});
await results.goto(`http://127.0.0.1:${port}/analytics.html`);
await results.waitForFunction(() => window.WhatsAnalyzeAnalytics);
await results.evaluate((request) => window.WhatsAnalyzeAnalytics.show(request), { text, locale: "en" });
await results.waitForFunction(() => window.rendered);
const cards = await results.locator("section").count();
const charts = await results.locator("canvas").count();
console.log(`analytics: ${cards} cards, ${charts} canvases`);
if (cards < 8 || charts < 5) process.exitCode = 1;
if (process.env.SHOTS) {
  await results.waitForTimeout(1500);
  await results.screenshot({ path: join(outDir, "smoke-analytics.png"), fullPage: true });
}

// Analytics in the app's own scroll view: the page reports its height.
{
  const view = await browser.newPage({ viewport: { width: 393, height: 852 } });
  await view.addInitScript(() => {
    window.rendered = false;
    window.heights = [];
    window.webkit = { messageHandlers: { ready: { postMessage() {} }, rendered: { postMessage() { window.rendered = true; } }, share: { postMessage() {} }, height: { postMessage(h) { window.heights.push(h); } } } };
  });
  await view.goto(`http://127.0.0.1:${port}/analytics.html`);
  await view.waitForFunction(() => window.WhatsAnalyzeAnalytics);
  await view.evaluate((request) => window.WhatsAnalyzeAnalytics.show(request), { text, locale: "en" });
  await view.waitForFunction(() => window.rendered && window.heights.length);
  await view.waitForTimeout(500);
  const heights = await view.evaluate(() => window.heights);
  const last = heights.at(-1);
  console.log(`analytics height: ${last}px (${heights.length} reports)`);
  if (!(last > 2000)) process.exitCode = 1;
  await view.close();
}

// The PDF tool's live preview.
{
  const view = await browser.newPage({ viewport: { width: 361, height: 420 }, deviceScaleFactor: 2 });
  const problems = [];
  view.on("pageerror", (e) => problems.push(e.message));
  await view.addInitScript(() => {
    window.renders = 0;
    window.webkit = { messageHandlers: { ready: { postMessage() {} }, rendered: { postMessage() { window.renders++; } } } };
  });
  await view.goto(`http://127.0.0.1:${port}/preview.html`);
  await view.waitForFunction(() => window.WhatsAnalyzePreview);
  await view.evaluate((r) => window.WhatsAnalyzePreview.show(r), { text, title: "Emma & Leo", locale: "en" });
  const bubbles = async (options) => {
    await view.evaluate((r) => window.WhatsAnalyzePreview.update(r), { options, fullAccess: false });
    await view.waitForTimeout(200);
    return view.evaluate(() => document.querySelector(".chat-preview")?.shadowRoot?.querySelectorAll(".cv-root *").length ?? 0);
  };
  const light = await bubbles({ style: "iphone-light" });
  const romance = await bubbles({ style: "romance", textSize: "l" });
  console.log(`preview: ${light} / ${romance} elements${problems.length ? `, problems: ${problems.join(" | ")}` : ""}`);
  if (light < 100 || romance < 100 || problems.length) process.exitCode = 1;
  if (process.env.SHOTS) await view.screenshot({ path: join(outDir, "smoke-preview.png") });
  await view.close();
}

// AI: the site's on-device analysis, with the app's model faked by the
// website's own sample reading (Apple's model only runs on a device).
{
  const reading = JSON.parse(await readFile(resolve(here, "web/static/sample/ai/en.json"), "utf8").catch(() => "null"))
    ?.readings?.none ?? { summary: "A chat.", vibe: "warm", topics: [], people: [], dynamics: [], highlights: [], answer: "" };
  const view = await browser.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 2 });
  const problems = [];
  view.on("pageerror", (e) => problems.push(e.message));
  view.on("console", (m) => m.type() === "error" && problems.push(m.text()));
  await view.addInitScript((reading) => {
    window.calls = [];
    window.saved = null;
    window.failed = null;
    window.webkit = { messageHandlers: {
      ready: { postMessage() {} },
      busy: { postMessage() {} },
      stop: { postMessage() {} },
      report: { postMessage(json) { window.saved = json; } },
      failed: { postMessage(f) { window.failed = f; } },
      // As the app's model: notes for each part, then the report as JSON.
      llm: { postMessage(request) {
        window.calls.push(request);
        const wantsReport = !!request.response_format;
        return Promise.resolve({ content: wantsReport ? JSON.stringify(reading) : "Notes: they plan trips and joke a lot.", finish: "stop" });
      } },
    } };
  }, reading);
  await view.goto(`http://127.0.0.1:${port}/ai.html`);
  await view.waitForFunction(() => window.WhatsAnalyzeAI);
  await view.evaluate((r) => window.WhatsAnalyzeAI.show(r), { text, locale: "en" });
  await view.click(".run__button");
  await view.waitForFunction(() => window.saved || window.failed, null, { timeout: 30_000 });
  const calls = await view.evaluate(() => window.calls.length);
  const failed = await view.evaluate(() => window.failed);
  const reportShown = (await view.locator(".report-summary").count()) ? await view.locator(".report-summary").innerText() : "";
  console.log(`ai: ${calls} model calls, ${failed ? `failed ${JSON.stringify(failed)}` : "report saved"}${problems.length ? `, problems: ${problems.join(" | ")}` : ""}`);
  if (failed || calls < 2 || problems.length || !reportShown.includes(reading.summary.slice(0, 30))) process.exitCode = 1;
  if (process.env.SHOTS) await view.screenshot({ path: join(outDir, "smoke-ai.png"), fullPage: true });
  await view.close();
}

// Tools: each of the site's tool pages for the same chat, at iPhone size.
for (const tool of ["message-counter", "word-counter", "chat-heatmap", "inactivity", "losing-interest", "always-texting-first"]) {
  const view = await browser.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 2 });
  const problems = [];
  view.on("pageerror", (e) => problems.push(e.message));
  view.on("console", (m) => (m.type() === "error" || m.text().startsWith("v-icon")) && problems.push(m.text()));
  await view.addInitScript(() => {
    window.rendered = false;
    window.webkit = { messageHandlers: { ready: { postMessage() {} }, rendered: { postMessage() { window.rendered = true; } } } };
  });
  await view.goto(`http://127.0.0.1:${port}/tools.html`);
  await view.waitForFunction(() => window.WhatsAnalyzeTools);
  await view.evaluate((request) => window.WhatsAnalyzeTools.show(request), { tool, text, locale: "en" });
  await view.waitForFunction(() => window.rendered);
  const sections = await view.locator(".landing-section").count();
  const hidden = await view.locator(".result__next:visible, .next-step:visible, .landing-hero:visible").count();
  console.log(`tool ${tool}: ${sections} result section(s)${problems.length ? `, problems: ${problems.join(" | ")}` : ""}`);
  if (sections < 1 || hidden > 0 || problems.length) process.exitCode = 1;
  if (process.env.SHOTS) await view.screenshot({ path: join(outDir, `smoke-tool-${tool}.png`), fullPage: true });
  await view.close();
}

await browser.close();
server.close();
