// Renders the sample chat through the built bundle in headless Chromium, the
// way the app's web view does, and writes the PDFs next to this script.
//   node scripts/smoke-test.mjs [chat.txt] [outDir]
import { createServer } from "node:http";
import { readFile, writeFile } from "node:fs/promises";
import { extname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { parseString } from "whatsapp-chat-parser";
import { createRequire } from "node:module";
import { availableParallelism } from "node:os";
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
const text = await readFile(chatPath, "utf8");

// Each part has pages of its own, so they run side by side, one per core;
// ONLY=pdf,ai runs just those.
const parts = {
  async pdf() {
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
  },
  async wrapped() {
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
  },
  async analytics() {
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
  },
  async height() {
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
  },
  async lenses() {
    // The results' AI chips and lenses open the app's AI screen: each posts
    // `ai` with the question its link to the website's AI page names.
    {
      const view = await browser.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 2 });
      const problems = [];
      view.on("pageerror", (e) => problems.push(e.message));
      view.on("console", (m) => (m.type() === "error" || m.text().startsWith("v-icon")) && problems.push(m.text()));
      await view.addInitScript(() => {
        window.rendered = false;
        window.asked = [];
        window.webkit = { messageHandlers: {
          ready: { postMessage() {} },
          rendered: { postMessage() { window.rendered = true; } },
          share: { postMessage() {} },
          ai: { postMessage(body) { window.asked.push(body); } },
        } };
      });
      await view.goto(`http://127.0.0.1:${port}/analytics.html`);
      await view.waitForFunction(() => window.WhatsAnalyzeAnalytics);
      await view.evaluate((request) => window.WhatsAnalyzeAnalytics.show(request), { text, locale: "en" });
      await view.waitForFunction(() => window.rendered);
      const chips = view.locator(".ask-ai__chip");
      await chips.first().waitFor();
      const chipCount = await chips.count();
      await chips.first().click();
      const lensChips = view.locator(".lenses__chip");
      await lensChips.nth(0).click();
      await view.locator(".lenses__ai").click();
      await lensChips.nth(1).click();
      const lensBody = await view.locator(".lenses__body").innerText();
      await view.locator(".lenses__ai").click();
      if (process.env.SHOTS) await view.locator(".lenses").screenshot({ path: join(outDir, "smoke-lenses.png") });
      const asked = await view.evaluate(() => window.asked.map((a) => a.ask).join(","));
      const url = view.url();
      console.log(`results AI: ${chipCount} chips, lenses asked ${asked}${problems.length ? `, problems: ${problems.join(" | ")}` : ""}`);
      if (chipCount < 5 || !/^\w+,effort,worried$/.test(asked) || !lensBody.trim() || !url.endsWith("/analytics.html") || problems.length) {
        process.exitCode = 1;
      }
      await view.close();
    }
  },
  async preview() {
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
      // The Pro design: a pattern behind the chat, a picture for Emma, the cover.
      const dot = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==";
      const design = {
        style: "custom",
        wallpaper: { kind: "pattern", pattern: "hearts", dim: 0 },
        avatars: ["Emma"],
        cover: { title: "Us", dedication: "", color: "#ffe4e6", photo: true, faces: true },
      };
      const images = { cover: dot, avatars: { Emma: dot } };
      const drawn = await view.evaluate(async (r) => {
        const seen = {};
        for (const name of ["chat", "cover"]) {
          await window.WhatsAnalyzePreview.update({ ...r, fullAccess: true, view: name });
          await new Promise((done) => setTimeout(done, 200));
          const root = document.querySelector(name === "chat" ? ".chat-preview" : ".cover-preview__page")?.shadowRoot;
          seen[name] = { images: root?.querySelectorAll("img").length ?? 0, text: root?.textContent ?? "", wallpaper: /url\(/.test(root?.querySelector(".cv-root")?.style.backgroundImage ?? "") };
        }
        return seen;
      }, { options: design, images });
      if (process.env.SHOTS) await view.screenshot({ path: join(outDir, "smoke-cover.png") });
      const designed = drawn.chat.wallpaper && drawn.chat.images > 0 && drawn.cover.images > 1 && drawn.cover.text.includes("Us");
      console.log(`preview design: ${designed ? "ok" : JSON.stringify(drawn).slice(0, 300)}`);
      if (!designed) process.exitCode = 1;
      console.log(`preview: ${light} / ${romance} elements${problems.length ? `, problems: ${problems.join(" | ")}` : ""}`);
      if (light < 100 || romance < 100 || problems.length) process.exitCode = 1;
      if (process.env.SHOTS) await view.screenshot({ path: join(outDir, "smoke-preview.png") });
      await view.close();
    }
  },
  async ai() {
    // AI: the site's on-device analysis, with the app's model faked (Apple's
    // model only runs on a device). The pipeline (utils/ai/onDevice) counts in
    // code and asks the model only to fill short slots held to a schema; the
    // fake fills them as a model would, and the report is composed from both.
    {
      const view = await browser.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 2 });
      const problems = [];
      view.on("pageerror", (e) => problems.push(e.message));
      view.on("console", (m) => m.type() === "error" && problems.push(m.text()));
      await view.addInitScript(() => {
        window.calls = [];
        window.saved = null;
        window.webkit = { messageHandlers: {
          ready: { postMessage() {} },
          busy: { postMessage() {} },
          stop: { postMessage() {} },
          memory: { postMessage(json) { window.saved = json; } },
          // As the app's model: each slot task answered with its JSON.
          llm: { postMessage(request) {
            window.calls.push(request);
            const system = request.messages?.[0]?.content ?? "";
            const answer = system.startsWith("You read one short excerpt")
              ? { topic: "Pancakes for breakfast", about: "They plan a lazy breakfast together.", tone: "warm", moment: 1 }
              : system.startsWith("You help answer")
                ? { note: "They make plans together and look forward to them." }
                : null;
            return Promise.resolve({ content: answer ? JSON.stringify(answer) : "They plan trips and joke a lot.", finish: "stop" });
          } },
        } };
      });
      await view.goto(`http://127.0.0.1:${port}/ai.html`);
      await view.waitForFunction(() => window.WhatsAnalyzeAI);
      await view.evaluate((r) => window.WhatsAnalyzeAI.show(r), { text, locale: "en" });
      await view.click(".private-mode__toggle");
      await view.click("#ai-private-mode .mode-card__btn");
      await view.waitForSelector("#ai-report, .ai-error", { timeout: 30_000 });
      await view.waitForFunction(() => window.saved, null, { timeout: 5_000 }).catch(() => {});
      const calls = await view.evaluate(() => window.calls.length);
      const failed = (await view.locator(".ai-error").count()) || !(await view.evaluate(() => JSON.parse(window.saved ?? "{}").readings?.length));
      const reportShown = await view.locator(".ai-page").innerText();
      console.log(`ai: ${calls} model calls, ${failed ? `failed ${JSON.stringify(failed)}` : "report saved"}${problems.length ? `, problems: ${problems.join(" | ")}` : ""}`);
      // The people by their names again (the model saw placeholders only).
      if (failed || calls < 2 || problems.length || !/Emma/.test(reportShown) || !/Leo/.test(reportShown)) process.exitCode = 1;
      if (process.env.SHOTS) await view.screenshot({ path: join(outDir, "smoke-ai.png"), fullPage: true });
      await view.close();
    }
  },
  async cloud() {
    // AI in the cloud: the page asks the app (`cloud`), which would add the Pro
    // proof and call the website. Faked here with a free preview in the
    // placeholders. What the page hands over must carry no real names.
    {
      const view = await browser.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 2 });
      const problems = [];
      view.on("pageerror", (e) => problems.push(e.message));
      view.on("console", (m) => m.type() === "error" && problems.push(m.text()));
      await view.addInitScript(() => {
        window.sent = [];
        window.saved = null;
        window.webkit = { messageHandlers: {
          ready: { postMessage() {} },
          busy: { postMessage() {} },
          memory: { postMessage(json) { window.saved = json; } },
          cloud: { postMessage(request) {
            window.sent.push(request);
            if (request.name !== "analyzeChatAi") return Promise.reject(new Error("not_subscribed"));
            return Promise.resolve({
              model: "fake",
              insights: {
                answer: "",
                answerShort: "",
                answerWhy: [],
                summary: "Person A and Person B plan breakfasts and trips.",
                vibe: "Breakfast club",
                timeline: { periods: [], moments: [] },
                captions: { mood: "", balance: "" },
                people: [],
                dynamics: [],
                topics: [],
                highlights: [],
                highlightCites: [],
                nextSteps: { try: "", ask: "", watch: "", watchBadge: "none" },
              },
              locked: { people: 1, dynamics: 1, topics: 1, highlights: 1 },
            });
          } },
        } };
      });
      await view.goto(`http://127.0.0.1:${port}/ai.html`);
      await view.waitForFunction(() => window.WhatsAnalyzeAI);
      await view.evaluate((r) => window.WhatsAnalyzeAI.show(r), { text, locale: "en", pro: false, onDevice: "notEligible" });
      // The line under the button says who gets the excerpts (App Review 5.1.2(i)).
      await view.waitForSelector("#ai-cloud .mode-card__btn");
      await view.evaluate(() => { window.consent = document.querySelector("#ai-cloud").innerText; });
      await view.click("#ai-cloud .mode-card__btn");
      await view.waitForFunction(() => window.saved, null, { timeout: 30_000 });
      const sent = await view.evaluate(() => JSON.stringify(window.sent.find((r) => r.name === "analyzeChatAi")?.data ?? null));
      const saved = JSON.parse(await view.evaluate(() => window.saved)).readings[0].report;
      const shown = await view.locator(".ai-page").innerText();
      const leaked = /Emma|Leo/.test(sent);
      console.log(`ai cloud: ${sent.length} bytes sent${leaked ? ", REAL NAMES SENT" : ""}, ranOn ${saved.ranOn}, locked ${JSON.stringify(saved.locked)}${problems.length ? `, problems: ${problems.join(" | ")}` : ""}`);
      const named = /OpenAI/.test(await view.evaluate(() => window.consent));
      if (!named) console.error("ai cloud: the AI provider is not named next to the button");
      if (leaked || !named || !/Person A/.test(sent) || saved.ranOn !== "cloud" || !saved.locked || !/Emma/.test(shown) || problems.length) {
        process.exitCode = 1;
      }
      if (process.env.SHOTS) await view.screenshot({ path: join(outDir, "smoke-ai-cloud.png"), fullPage: true });

      // Names written without spaces around them, or with a prefix or a particle
      // on them, are replaced too; and someone quoted in a pasted message is no
      // member of the chat.
      for (const [people, message, names] of [
        [["佐藤 美咲", "田中 健太"], "美咲さんと健太の返信", /美咲|健太/],
        [["李美麗", "林家豪"], "家豪每次都遲到，美麗說的", /家豪|美麗/],
        [["김지민", "박서준"], "서준이 때문에 늦었어 지민아", /서준|지민/],
        [["נועה כהן", "יונתן לוי"], "תגידי ליונתן שנועה מחכה", /יונתן|נועה/],
      ]) {
        const chat = [
          `[13/09/2025, 10:00:00] ${people[0]}: ${message}`,
          `[13/09/2025, 10:01:00] ${people[1]}: look`,
          "[01/02/2024, 08:00:00] Bruno Lima: pasted",
          `[13/09/2025, 10:02:00] ${people[0]}: ok`,
        ].join("\n");
        await view.goto(`http://127.0.0.1:${port}/ai.html`);
        await view.waitForFunction(() => window.WhatsAnalyzeAI);
        await view.evaluate((r) => window.WhatsAnalyzeAI.show(r), { text: chat, locale: "en", pro: false, onDevice: "notEligible" });
        await view.click("#ai-cloud .mode-card__btn");
        await view.waitForFunction(() => window.saved, null, { timeout: 30_000 });
        const digest = await view.evaluate(() => window.sent.find((r) => r.name === "analyzeChatAi").data.digest);
        const leak = names.test(JSON.stringify(digest));
        console.log(`ai cloud, ${people[0]}: ${digest.participants.length} people${leak ? ", REAL NAMES SENT" : ""}`);
        if (leak || digest.participants.length !== 2) process.exitCode = 1;
      }
      await view.close();
    }
  },
  async ask() {
    // AI: opened from the results or Wrapped with a question, the form has it
    // picked, as the site's `?ask=` does.
    for (const [ask, expected] of [["effort", "chip"], ["year", "custom"]]) {
      const view = await browser.newPage({ viewport: { width: 393, height: 852 } });
      await view.addInitScript(() => {
        window.webkit = { messageHandlers: { ready: { postMessage() {} } } };
      });
      await view.goto(`http://127.0.0.1:${port}/ai.html`);
      await view.waitForFunction(() => window.WhatsAnalyzeAI);
      await view.evaluate((r) => window.WhatsAnalyzeAI.show(r), { text, locale: "en", ask });
      await view.waitForSelector(".mode-card__asked");
      // Asked from a link: the question leads the cloud card.
      const picked = await view.locator(".mode-card__asked").allInnerTexts();
      const typed = (await view.locator("textarea.ask__input").first().inputValue().catch(() => "")) || "";
      console.log(`ai ask=${ask}: picked ${JSON.stringify(picked)}${typed ? `, asks "${typed}"` : ""}`);
      const ok = expected === "custom" ? picked.length === 1 && /20\d\d/.test(typed) : picked.length === 1 && !typed;
      if (!ok) process.exitCode = 1;
      await view.close();
    }
  },
  // Another messenger's export: one chat is written down as a WhatsApp export
  // the site's own parser reads back the same; of several, one is picked.
  async imports() {
    const page = await browser.newPage();
    await page.addInitScript(() => {
      window.webkit = { messageHandlers: { ready: { postMessage() {} } } };
    });
    await page.goto(`http://127.0.0.1:${port}/pdf.html`);
    await page.waitForFunction(() => window.WhatsAnalyzePDF);
    const message = (id, date, from, text) => ({ id, type: "message", date, date_unixtime: String(Date.parse(`${date}Z`) / 1000), from, from_id: `user${from}`, text });
    const chat = (name, id) => ({
      name, type: "personal_chat", id,
      messages: [
        message(1, "2026-03-04T10:00:01", "Mia", "hi: how are you?"),
        message(2, "2026-05-06T11:00:02", "Jonas", "good\nand you?"),
        message(3, "2026-05-07T12:00:03", "Mia", "fine 🎉"),
      ],
    });
    const run = (json, pick) =>
      page.evaluate((r) => window.WhatsAnalyzePDF.importChat(r), {
        url: `data:application/json,${encodeURIComponent(JSON.stringify(json))}`, name: "result.json", pick,
      });
    const one = await run(chat("Mia", 1));
    const back = (await parseString(one.text ?? "")).map((m) => `${m.author}|${m.message}|${m.date.getMonth() + 1}`);
    const all = { chats: { list: [chat("Mia", 1), chat("Lena", 2)] } };
    const several = await run(all);
    const picked = several.chats ? await run(all, several.chats[1].id) : {};
    const ok = back.join(";") === "Mia|hi: how are you?|3;Jonas|good\nand you?|5;Mia|fine 🎉|5" && several.chats?.length === 2 && !!picked.text;
    console.log(`imports: ${ok ? "ok" : JSON.stringify({ one, back, several, picked }).slice(0, 600)}`);
    if (!ok) process.exitCode = 1;
    await page.close();
  },
  // "What should I reply?": the paste box without a chat, the coach with one.
  async reply() {
    for (const [name, chat, shown] of [["paste", "", "#paste-reply-message"], ["chat", text, ".coach"]]) {
      const view = await browser.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 2 });
      const problems = [];
      view.on("pageerror", (e) => problems.push(e.message));
      await view.addInitScript(() => {
        window.webkit = { messageHandlers: { ready: { postMessage() {} }, memory: { postMessage() {} } } };
      });
      await view.goto(`http://127.0.0.1:${port}/ai.html`);
      await view.waitForFunction(() => window.WhatsAnalyzeAI);
      await view.evaluate((r) => window.WhatsAnalyzeAI.show(r), { text: chat, locale: "en", tool: "what-to-reply", pro: true });
      const ok = await view.locator(shown).first().waitFor({ timeout: 10_000 }).then(() => true, () => false);
      console.log(`reply ${name}: ${ok ? "shown" : "NOT SHOWN"}${problems.length ? `, problems: ${problems.join(" | ")}` : ""}`);
      if (!ok || problems.length) process.exitCode = 1;
      if (process.env.SHOTS) await view.screenshot({ path: join(outDir, `smoke-reply-${name}.png`) });
      await view.close();
    }
  },
  async tools() {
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
  },
};
const only = process.env.ONLY?.split(",");
const queue = Object.keys(parts).filter((name) => !only || only.includes(name));
await Promise.all(
  Array.from({ length: Math.min(4, availableParallelism()) }, async () => {
    for (let name = queue.shift(); name; name = queue.shift()) {
      const started = Date.now();
      try {
        await parts[name]();
      } catch (error) {
        console.error(`${name}: ${error.message}`);
        process.exitCode = 1;
      }
      console.log(`-- ${name} ${Date.now() - started} ms`);
    }
  }),
);

await browser.close();
server.close();
