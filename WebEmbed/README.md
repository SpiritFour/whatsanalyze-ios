# Web embed

The web app's own code, bundled for the iOS app's web views, so the app's PDF
and Wrapped story look exactly like whatsanalyze.com's without porting them.

- `web/` — **verbatim copies** of files from the whatsanalyze repo, at the
  commit in `WEB_VERSION`. Never edit them here; change the web repo and sync.
- `src/` — the iOS-side entry points: what the web pages do around that code
  (parse the export, labels, access rules), exposed to Swift on `window`.
- `pdf.html` — the PDF engine, run in a hidden web view
  (`App/Core/WebEmbed.swift`): the web's `renderChatViewPdf`.
- `wrapped.html` — the Wrapped story, shown full screen
  (`App/Features/Wrapped/WrappedView.swift`): the web's `StoryCarousel` and
  slides, fed by the web's own Wrapped parser.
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

## One piece copied by hand

`src/WrappedApp.vue` holds a copy of the slide list from
`pages/wrapped/results.vue` (marked in the file). When the web adds, removes
or reorders slides, copy that block again after syncing.

## What differs from the website

- The preview's last page (it sells the PDF on the website, with a price) is
  left out: an iOS app may not point to outside purchases.
- PDFs are written on the page instead of a Web Worker inside the app.
- Wrapped has no share links (they need the website's backend); the slide
  cards' own share/save buttons still work. No site header or footer.
