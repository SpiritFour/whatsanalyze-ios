// The App Store screenshots: a caption over each screen in raw/<language>/.
// The phone runs off the bottom edge, which also keeps the PDF screen's prices
// out (App Review guideline 2.3.7: no prices in screenshots).
//
//   cd WebEmbed && npm ci && npm install --no-save playwright@1.63.0
//   npx playwright install chromium && node ../appstore/screenshots/render.mjs
import { existsSync, mkdirSync, readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const { chromium } = createRequire(`${process.cwd()}/`)("playwright");
const here = fileURLToPath(new URL(".", import.meta.url));
const data = (file, type) => `data:${type};base64,${readFileSync(here + file, "base64")}`;

// App Store Connect's display sizes: 6.3" is the required one, 6.9" the largest.
const sizes = { "6.9": [1320, 2868], "6.3": [1206, 2622] };
const dark = ["#0d1418", "#174a48", "#f5f5f7"];
const teal = ["#2ac5a8", "#157a66", "#ffffff"];
const light = ["#f5f5f7", "#cdeee6", "#1d1d1f"];

// Screen, colours, then the headline and the line below it per language.
const shots = [
  ["stats", teal, {
    "en-US": ["Who really texts more?", "Your chat in numbers, person by person"],
    "de-DE": ["So schreibt ihr wirklich", "Emojis, Wörter und Uhrzeiten, für jede Person"],
  }],
  ["wrapped", dark, {
    "en-US": ["Your chat, Wrapped", "Its best moments as a story to share"],
    "de-DE": ["Euer Chat als Wrapped", "Die besten Momente als Story zum Teilen"],
  }],
  ["story", light, {
    "en-US": ["The story of you two, told by AI", "The turning points, with the messages behind them"],
    "de-DE": ["Eure Geschichte, erzählt von KI", "Die Wendepunkte und die Nachrichten dahinter"],
  }],
  ["pdf", teal, {
    "en-US": ["Keep it as a book", "Your chat as a PDF, in many designs"],
    "de-DE": ["Ein Buch zum Aufheben", "Euer Chat als PDF, in vielen Designs"],
  }],
  ["months", light, {
    "en-US": ["How it felt, month by month", "Laughs, warm words and sorrys over time"],
    "de-DE": ["Wie es sich angefühlt hat", "Lacher, liebe Worte und Sorrys, Monat für Monat"],
  }],
  ["laugh", dark, {
    "en-US": ["Relive the best lines", "The messages that made you laugh the most"],
    "de-DE": ["Die besten Sprüche", "Worüber ihr am meisten gelacht habt"],
  }],
  ["tools", teal, {
    "en-US": ["Always texting first?", "Tools for the questions you keep asking"],
    "de-DE": ["Schreibst immer du zuerst?", "Tools für die Fragen, die dich beschäftigen"],
  }],
  ["home", dark, {
    "en-US": ["Private by default", "Stored and analyzed on your iPhone. No account."],
    "de-DE": ["Von Anfang an privat", "Auf deinem iPhone gespeichert und ausgewertet. Ohne Konto."],
  }],
];

const browser = await chromium.launch();
for (const language of ["en-US", "de-DE"]) {
  for (const [size, [width, height]] of Object.entries(sizes)) {
    // Drawn for 1320 points, scaled to the display size.
    const page = await browser.newPage({ viewport: { width, height } });
    mkdirSync(`${here}${language}/${size}`, { recursive: true });
    for (const [index, [screen, [from, to, ink], texts]] of shots.entries()) {
      const raw = `raw/${language}/${screen}.png`;
      if (!existsSync(here + raw)) throw new Error(`missing ${raw}`);
      const [title, line] = texts[language];
      await page.setContent(`<!doctype html><html lang="${language}"><style>
        @font-face { font-family: Inter; src: url(${data("inter.woff2", "font/woff2")}); font-weight: 100 900 }
        * { box-sizing: border-box; margin: 0 }
        html { zoom: ${width / 1320} }
        body { position: relative; width: 1320px; height: 2870px; overflow: hidden; text-align: center;
          font-family: Inter; color: ${ink}; background: linear-gradient(${from}, ${to}) }
        header { height: 660px; padding: 50px 80px 0; display: flex; flex-direction: column; justify-content: center; gap: 36px }
        h1 { font-size: 118px; line-height: 1.06; font-weight: 800; letter-spacing: -.035em; text-wrap: balance }
        p { font-size: 50px; line-height: 1.3; font-weight: 500; opacity: .82; text-wrap: balance }
        img { position: absolute; top: 690px; left: 74px; width: 1172px; border: 16px solid #0b0f12;
          border-radius: 150px; box-shadow: 0 40px 110px #0006 }
      </style><header><h1>${title}</h1><p>${line}</p></header><img src="${data(raw, "image/png")}">`);
      await page.evaluate(() => Promise.all([document.fonts.ready, document.images[0].decode()]));
      // JPEG: App Store Connect refuses pictures with an alpha channel.
      await page.screenshot({ path: `${here}${language}/${size}/${index + 1}-${screen}.jpg`, type: "jpeg", quality: 92 });
    }
    await page.close();
  }
}
await browser.close();
