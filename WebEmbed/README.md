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
- `analytics.html` — a chat's analysis (`App/Features/Analytics/AnalyticsView.swift`):
  the cards of `components/charts/Results.vue`, for the web's own `Chat`.
  Sharing a card goes to the app's share sheet.
- `src/shims/` — stand-ins for what only the website has: Nuxt's runtime
  (`useLocalePath`, `NuxtLink`, …), analytics (none in the app) and Firestore
  share links (the app is offline). `vite.config.js` recreates Nuxt's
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
- Wrapped has no share links (they need the website's backend); the slide
  cards' own share/save buttons still work. No site header or footer.
