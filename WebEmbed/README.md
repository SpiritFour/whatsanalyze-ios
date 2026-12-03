# Web embed

The web app's own code, bundled for the iOS app's web views, so the app's PDF,
Wrapped story and analysis look exactly like whatsanalyze.com's without porting them.

- `web/` — **verbatim copies** of files from the whatsanalyze repo, at the
  commit in `WEB_VERSION`. Never edit them here; change the web repo and sync.
- `src/` — the iOS-side entry points: what the web pages do around that code
  (parse the export, labels, access rules), exposed to Swift on `window`.
- `pdf.html` — the PDF engine, run in a hidden web view
  (`App/Core/WebEmbed.swift`): the web's `renderChatViewPdf`, with the
  analysis pages made of the analysis page's own cards, drawn by the web's
  `components/pdf/AnalyticsCapture.vue` as on the website.
- `wrapped.html` — the Wrapped story, shown full screen
  (`App/Features/Wrapped/WrappedView.swift`): the web's `StoryCarousel` and
  slides, fed by the web's own Wrapped parser.
- `preview.html` — the PDF tool's live preview (`components/tools/ChatPreview.vue`
  with the PDF code's `chatViewHtml`/`chatViewCss`, as `ChatPdfTool.vue`
  shows it), redrawn on every choice in the app's PDF screen
  (`App/Features/PDF/PDFToolView.swift`). `src/pdfChat.ts` holds what the PDF
  and the preview both work out around the PDF code (options, labels).
- `ai.html` — the site's AI chat analysis on the device
  (`App/Features/AI/AIView.swift`): the ask form of
  `pages/tools/ai-chat-analyzer.vue` (copied by hand into `src/AiApp.vue`,
  marked), `analyzeLocally` and `AiReport.vue`. The site's model worker is
  replaced (`src/ai.ts`) by Apple's on-device model, answering the same
  chat-style requests through the `llm` message (`OnDeviceModel.swift`).
- Media: the photos, video posters and voice messages the app keeps with a
  chat are served at `wa-embed://app/media/<chat id>/` and handed to the PDF
  code as attachments read on demand (`src/pdfChat.ts`). A video, which the
  site's PDF only names, is printed as its poster frame with 🎬 and its length.
- `tools.html` — one of the site's tool pages (`pages/tools/*.vue`: message
  counter, word counter, heatmap, inactivity, losing interest, always texting
  first), verbatim, showing its results for the app's chat
  (`App/Features/Tools/ToolsView.swift`). `pdf.html` also makes the court
  transcript (`renderCourtPdf`, the court-evidence and proof-of-relationship
  PDF).
- `analytics.html` — a chat's analysis (`App/Features/Analytics/AnalyticsView.swift`):
  the cards of `components/charts/Results.vue`, for the web's own `Chat`.
  In the app it sits under the chat's native header in one scroll: the page
  reports its height (`height`) and is shown that tall.
  Sharing a card goes to the app's share sheet.
- `src/shims/ToolDropzone.vue`, `landing.ts`, `VIcon.ts` — the tool pages'
  website-only parts: the upload box hands the page the app's chat (parsed
  and analysed by the site's own code); of the landing sections only the
  results show (those appearing once the chat is in), not the hero, examples,
  FAQ or offers; Vuetify's `<v-icon>` becomes an inline SVG from `@mdi/js`
  (the icons the copied files name, found at build time). `sync-web.sh` does
  not copy what these replace (`CLOSURE_EXCEPT`).
- `src/shims/` — stand-ins for what only the website has: Nuxt's runtime
  (`useLocalePath`, `NuxtLink`, …), `window.gtag` (the site's analytics events
  go to the app's Firebase, `Telemetry.swift`) and Firestore share links (the
  web views are offline). `vite.config.js` recreates Nuxt's
  auto-imports and component names.

The app serves the built files from its bundle through the private
`wa-embed://` scheme; nothing is loaded from the network.

## Update from the web

```bash
cd WebEmbed
npm run sync -- ../../whatsanalyze   # path to a checkout at the commit you want
npm ci && npm run build              # → ../App/Resources/WebEmbed (git-ignored)
npm test                             # renders the sample chat in Chromium
```

`sync` copies the import closure of the entry files, so files the web code
starts importing come along. Commit `web/` and `WEB_VERSION`; CI builds the
bundle before building the app.

`npm test` needs Playwright (`npm install --no-save playwright`), or set
`PLAYWRIGHT_PATH` to an installed copy.

## Two pieces copied by hand

- `src/WrappedApp.vue` holds a copy of the slide list from
  `pages/wrapped/results.vue`. When the web adds, removes or reorders slides,
  copy that block again after syncing.
- `src/AnalyticsApp.vue` holds a copy of the cards of
  `components/charts/Results.vue` (synced into `web/` for comparison). When
  the web changes them, copy that block again; new components it names must
  be added to the entries in `scripts/sync-web.sh`.

Both blocks are marked in the files.

## What differs from the website

- The preview's last page (it sells the PDF on the website, with a price) is
  left out: an iOS app may not point to outside purchases.
- PDFs are written on the page instead of a Web Worker inside the app.
- The analysis cards for the PDF are pictured one at a time (`src/pdf.ts`,
  `captureCards`, following `AnalyticsCapture.vue`'s `cardsIn`), not as one
  picture cut up: that one is about 2000 × 9500 px, beyond the 4096 × 4096 a
  canvas may have in iOS WebKit. The charts are finished at once before the
  pictures are taken, as a hidden web view may run their animation slowly.
- The analysis has no download popup, share link, AI card or chat viewer:
  the app has its own PDF screen, and the rest needs the website.
- The tools: no AI tools (AI chat analyzer, same fight again, what to reply,
  the coach; they need the website's backend or a downloaded model). The
  results' AI next step and links to the website are hidden
  (`src/ToolsApp.vue`, by the site's class names `.result__next` and
  `.next-step`).
- The court transcript fingerprints the export's `_chat.txt` (the app keeps
  only the chat's text) and includes no media.
- Wrapped has no share links (they need the website's backend); the slide
  cards' own share/save buttons still work. No site header or footer.
