# Porting plan: whatsanalyze.com → native iOS

Scope for the first releases: **Analytics**, the **Chat-to-PDF tool** and
**Wrapped**. AI coach/readings, the situation tools (losing interest, what to
reply, …), court evidence PDF, the saved-chat library, share links and the
Firebase/Stripe backend stay web-only for now.

Target: iOS 27+, Xcode 27, Swift 6, SwiftUI, Swift Charts, StoreKit 2.

## Guiding decisions

| Decision | Why |
| --- | --- |
| **Everything on device.** No backend, no account, no upload. | Same promise as the web. StoreKit replaces Stripe/Firebase entirely, so the app needs no server for v1. |
| **Logic in a Swift package (`WhatsAnalyzeKit/ChatKit`), UI in the app.** | The package uses Foundation only, builds and tests on Linux CI (`swift:6.2`) in seconds, and is where web parity is checked. |
| **Port, don't reinvent, the numbers.** Same regexes, same thresholds, same names. | A chat must give the same totals, roles and texting age on the web and in the app — users compare. `ParityTests` pins the parser against `whatsapp-chat-parser` output. |
| **Native rendering instead of the web's HTML→PDF pipeline.** | TextKit/Core Graphics draws vector text and *colour emoji* straight into the PDF, so the Twemoji sprite, the offscreen iframe, html2canvas and the worker in `utils/pdf/` are not needed. Styles (`chatStyles.ts`) are ported as data. |
| **XcodeGen (`project.yml`), no committed `.xcodeproj`.** | No merge conflicts in project files; CI generates the project. |
| **Prices mirror `utils/pricing.ts`.** | Pro €9.99/month with €4.99 first month (intro offer), one chat's full PDF €7.99. Yearly Pro is new for iOS (suggested €59.99). |

## Design sync with the web (decided)

Wrapped and the chat PDF are not ported: the app runs the web app's own code
in a web view (`WebEmbed/`, see its README). The web repo is not changed;
its files are copied verbatim by `npm run sync` at a recorded commit
(`WebEmbed/WEB_VERSION`), and the app is updated by syncing again. Analytics,
the library, the share extension and the paywall stay native SwiftUI, styled
with the web's design tokens (`App/Core/Theme.swift`).

## Web → iOS map

| Web (whatsanalyze repo) | iOS | Status |
| --- | --- | --- |
| `whatsapp-chat-parser` 4.0.2 `parseString` | `ChatKit/Parsing/WhatsAppParser.swift` | ✅ ported 1:1, parity tests |
| `Parser.readFile`, `utils/zipChatText.ts` (zip / txt) | `ChatArchive.swift` (ZIPFoundation, only `_chat.txt` extracted) | ✅ |
| `utils/systemMessages.js`, `utils/wrapped/patterns.js` | `Patterns.swift` | ✅ media, deleted, edited, laugh, encryption notice · ⏳ `mediaKind`, links, phrases |
| `utils/chatFingerprint.ts` | `Chat.fingerprint` | ✅ (djb2, same seed) |
| `utils/stopwords.js` | `Words.swift` + `Resources/stopwords.txt` (generated) | ✅ |
| `utils/transformChatData.js` (Chat class) | `ChatAnalysis.swift` | ✅ share, timeline, hourly, weekday, words, emoji, fun facts · ⏳ "Others" colour rules, radar data, text stats parity |
| `components/charts/*` (Chart.js) | `AnalyticsView.swift` (Swift Charts) | ✅ donut, line, bars, word/emoji lists · ⏳ word & emoji cloud (`utils/wordCloud.js`), radar, highlights section |
| `utils/wrapped/highlights.js` | `Wrapped/Highlights.swift` | ✅ totals, people, texting age, roles, signature words, clock, chronotype, streak, silence |
| `utils/wrapped/moments.js` | — | ⏳ chemistry, stuff, funniest, burst, waited, marathon, latest night, laughs caused, phrases |
| `utils/wrapped/parsing/analyzer/*` | — | ⏳ first messages, emoji over time, active dates (only those the slides use) |
| `pages/wrapped/results.vue` + `components/wrapped/Stories/*` | `WrappedView.swift` | ✅ Cover, Total, Clock, Podium, TextingAge, Roles, Records, Finale · ⏳ FirstMessages, Guess (×4), Funniest, SoftSide, LeftOnRead, Chemistry, Words, Stuff, Rhythm, Lines; auto-advance + progress bars; share cards |
| `utils/wrapped/shareCard.ts` | — | ⏳ `ImageRenderer` → `ShareLink` (Instagram story size) |
| `utils/pdf/chatStyles.ts` | `ChatKit/PDF/ChatPDFStyle.swift` | ✅ all 10 presets, Pro flags |
| `utils/pdf/chatDesign.ts` (`isPremiumDesign`, `printableDesign`) | `ChatPDFOptions` | ✅ styles · ⏳ custom colours, fonts, book mode, wallpaper, cover, avatars |
| `utils/pdf/chatView.ts`, `chatPdf.ts`, `builder.ts`, `emit.ts` | `ChatPDFRenderer.swift` | ✅ bubbles, names, times, day pills, notices, folio, free sample + outro · ⏳ cover page, analysis pages, photos from the zip, voice notes, date range filter, progress/off-main rendering |
| `components/tools/ChatPdfTool.vue` | `PDFToolView.swift` | ✅ style, me, times, notices, paper, size, preview, share · ⏳ live preview while editing |
| `stores/subscription.ts`, Stripe functions | `Store.swift` (StoreKit 2) | ✅ products, entitlements, updates listener, restore |
| `composables/useOneTimePurchase.ts` (`unlocksChat`) | `Store.handle` + `AccessState.unlockedChats` | ✅ consumable tied to the chat fingerprint |
| `stores/wrapped/uploadAccessStore.ts` | `AccessState.wrappedChats` | ✅ 3 free chats in total (the web had 1/day) |
| `i18n/` (en, de, es, fr, it, pt) | `Localizable.xcstrings` | ⏳ English source only; import translations |
| `composables/useAnalytics.ts` (GA4) | — | ❌ none for now: no analytics SDK |
| Sentry | — | ❌ none for now: crashes via Xcode Organizer / TestFlight feedback |

## Paywall matrix

| Feature | Free | One-time (per chat) | Pro |
| --- | --- | --- | --- |
| Analytics (all charts, fun facts) | ✅ | ✅ | ✅ |
| Chat PDF, first 100 messages, free looks | ✅ | ✅ | ✅ |
| Chat PDF, whole chat | — | ✅ that chat | ✅ |
| PDF Pro looks (romance, vintage, midnight, pastel, contrast, later custom/fonts/cover/wallpaper) | preview only | ✅ that chat | ✅ |
| Analytics pages inside the PDF | — | ✅ that chat | ✅ |
| Wrapped | 3 different chats in total (replays free) | — | unlimited |

Rules live in `ChatKit/Access/Access.swift` (`AccessState.allows`) and are unit
tested; the app only asks `store.access.allows(...)`.

## Phases

### Phase 0 — Foundation (this commit)
- XcodeGen project, iOS 27 target, Swift 6, `WhatsAnalyzeKit` package.
- Parser, archive reader, analysis, highlights, PDF styles, access rules + tests.
- App shell: import via file picker / share sheet / "Open in", sample chat,
  Analytics, PDF tool, Wrapped, StoreKit paywall, StoreKit config for local tests.
- CI: Linux package tests + simulator build on PRs; TestFlight on `main`.

### Phase 1a — WhatsApp integration (done)
- Share extension `WhatsAnalyzeShare`: WhatsApp → Export Chat → WhatsAnalyze.
  It keeps only the chat text (no media) and drops it in the App Group inbox
  (`ChatInbox`); the app imports it when it comes to the foreground and opens it.
  "Open in" via document types stays as a second route.
- Saved chats (`ChatLibraryStore`: `index.json` + one text file per chat in
  the App Group container), rename, delete, the same export kept once.
- Start page: the library, or the export guide when it is empty; the guide is
  also behind the "?" button.
- A chat opens on its analytics; PDF and Wrapped (main action) sit in the
  bottom toolbar.
- Not possible on iOS: a share extension cannot launch its app, so after
  sharing the user taps Done and opens WhatsAnalyze; the new chat opens on
  its own.

### Phase 1 — First TestFlight (internal) (done)
1. App Store Connect: create app record (bundle id), the subscription group
   "Pro" with monthly (+ €4.99 intro month) and yearly, the consumable
   "Full chat PDF"; fill tax/banking (needed before IAP works in TestFlight).
2. Run the TestFlight workflow; smoke test on device with real exports from
   iOS **and** Android, in several languages and 12/24 h clocks.
4. Large chats: parse with progress; measure 100k+ message exports; move PDF
   rendering off the main actor (draw in a detached task; UIKit text drawing is
   thread-safe for PDF contexts).

### Phase 2 — Analytics parity
- Word cloud and emoji cloud (port `utils/wordCloud.js` spiral layout to a
  SwiftUI `Canvas`).
- Radar charts, highlights section (`components/highlights/*`), group "Others".
- Golden tests: run `transformChatData.js` in Node on the fixtures, store JSON,
  compare in `ChatKitTests` (same approach as `ParityTests`).

### Phase 3 — PDF parity
- Cover page (title, dedication, faces), outro, analysis pages (render the
  analytics cards with `ImageRenderer` → images on pages, like the web's
  `AnalyticsCapture`).
- Photos and voice notes from the zip (`utils/attachments.ts`), date range.
- Pro design: custom colours, fonts, wallpaper patterns/photo, avatars, book mode.
- Live preview: render the first page(s) on every option change.

### Phase 4 — Wrapped parity
- Port `moments.js` (chemistry, funniest, left on read, …) + golden tests.
- Remaining slides incl. the four "Guess" games, auto-advancing carousel with
  progress bars, haptics, sound (`static/sounds/whoosh.mp3`).
- Share cards (summary, age, roles, sync) via `ImageRenderer` + `ShareLink`.

### Phase 5 — Release
- Localisation (de, es, fr, it, pt from the web's i18n), App Store screenshots,
  privacy label "Data Not Collected" (no analytics or crash SDK), App Review notes
  explaining WhatsApp export.
- Keep the free-Wrapped count and per-chat PDF unlocks in the Keychain (they
  are in UserDefaults now, so reinstalling resets them).
- Optional: unlocks synced via iCloud key-value store (consumables are not
  restorable by StoreKit), library of saved chats (SwiftData), widgets.

## Decisions taken
- Bundle id: `com.whatsanalyze.app`.
- One-time purchase: per-chat consumable (web parity) for now.
- Wrapped: 3 different chats free in total, then Pro.
- No analytics or crash-reporting SDK for now.
