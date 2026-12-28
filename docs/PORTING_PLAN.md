# Porting plan: whatsanalyze.com → native iOS

Scope: **Analytics** (with the AI questions and "Look closer" lenses), the
**Chat-to-PDF tool**, **Wrapped** and **every tool on whatsanalyze.com/tools
that works on the device** (counters, heatmap, inactivity, losing interest,
always texting first, court evidence and proof of relationship), the **AI
reading on the device** (Apple's model), plus a library of saved chats with
their photos, videos and voice messages, and WhatsApp's share sheet. The
cloud AI and the AI tools built on it use the website's Cloud Functions
([cloud-ai.md](cloud-ai.md)).

Target: iOS 27+, Xcode 27, Swift 6, SwiftUI, StoreKit 2.

## Guiding decisions

| Decision | Why |
| --- | --- |
| **On device by default.** No account; only the cloud AI, when started, sends anonymized excerpts. | Same promise as the web. StoreKit replaces Stripe. |
| **The web's own code for what users see of a chat.** Analytics, Wrapped and the PDF run in web views (`WebEmbed/`). | They look and count exactly as on whatsanalyze.com, and a web change reaches the app by syncing, not by porting it again. |
| **Native for the app around it.** Library, share extension, PDF options, paywall in SwiftUI, styled with the web's design tokens (`App/Core/Theme.swift`). | These are the parts where iOS conventions matter and the web has no counterpart (share sheet, StoreKit). |
| **A small Foundation-only Swift package (`WhatsAnalyzeKit/ChatKit`).** | Parser, fingerprint, library and paywall rules build and test on Linux CI in seconds. `ParityTests` pins the parser against `whatsapp-chat-parser` output. |
| **XcodeGen (`project.yml`), no committed `.xcodeproj`.** | No merge conflicts in project files; CI generates the project. |
| **Prices mirror `utils/pricing.ts`.** | Pro €9.99/month with €4.99 first month (intro offer), one chat's full PDF €7.99. Yearly Pro is new for iOS. |

## Design sync with the web

The web repo is not changed for the app. Its files are copied verbatim by
`npm run sync` at a recorded commit (`WebEmbed/WEB_VERSION`), and the app is
updated by syncing again. Two blocks are copied by hand (the Wrapped slide
list, the analysis cards); see `WebEmbed/README.md`.

## Web → iOS map

| Web (whatsanalyze repo) | iOS | Status |
| --- | --- | --- |
| `components/charts/Results.vue` + cards, its tabs | `analytics.html` in `AnalyticsView`; Statistics and AI analysis as tabs of `ChatDetailView` | ✅ web code · no download popup (summary picture) or link to the statistics |
| `components/ai/AskAiCard.vue` (AI chips under the results' title), `components/charts/ResultsLenses.vue` ("Look closer": always texting first, losing interest) | `analytics.html`; their links to the AI page open `AIView` with the question picked (`ai` message, `AIView(loaded:ask:)`) | ✅ web code · a kept reading shows only if it answered that question |
| `pages/wrapped/results.vue`, `components/wrapped/*`, `utils/wrapped/parsing` | `wrapped.html` in `WrappedView` | ✅ web code, all slides, the AI cards (Pro), the drawn picture and share links (`CloudFunctions.storeShare`) · opens no links: they open on the website |
| `utils/pdf/*` (`renderChatViewPdf`) | `pdf.html` in a hidden web view (`WebEmbed.swift`) | ✅ web code · no outro page selling the PDF |
| `pages/tools/index.vue`, `composables/useSiteNav.ts` (the tools hub) | `ToolsView` | ✅ every tool, in the website's groups (analysis, PDF, situations) and order, with its colours |
| `pages/tools/{message-counter,word-counter,chat-heatmap,inactivity,losing-interest,always-texting-first}.vue` | `tools.html` in `ToolsView` | ✅ the pages verbatim, results only (hero, examples, FAQ, AI offers hidden) |
| `pages/tools/{court-evidence,proof-of-relationship}.vue` (`components/tools/CourtPdfSection.vue`) | Tools → the PDF screen's court transcript (`PDFToolView(document: .court)`); `renderCourt` in `pdf.html` | ✅ their own tools, both the court transcript as on the website · A4/Letter, preview free, whole transcript with Pro or the chat's unlock · fingerprints `_chat.txt`, no media · the pages' explaining sections and FAQ (with web prices) not shown |
| `pages/tools/whatsapp-to-pdf.vue` | Tools → the PDF screen's chat book | ✅ |
| `pages/tools/ai-chat-analyzer.vue` (cloud and on the device) | `ai.html` in `AIView`: the page itself; Apple's on-device model (`OnDeviceModel.swift`) | ✅ web code: questions, report with charts, coach, share picture and link, earlier readings, the sample's premade readings |
| `same-fight-again`, `new-year-resolutions` (in season), `what-to-reply` | Tools → Situations; `what-to-reply` is the page itself, also without a chat from the library | ✅ the website's functions, with App Store Pro or web Pro ([cloud-ai.md](cloud-ai.md)) |
| `components/tools/ChatPdfTool.vue`, `ChatPdfDesign.vue`, `CoverPreview.vue` | `PDFToolView.swift`, `PDFDesignControls.swift` (native form, chat book and court transcript) | ✅ every option, with the website's live previews of the pages and the cover · the design's pictures are not kept for the next PDF |
| `components/pdf/AnalyticsCapture.vue` (cards as pictures in the PDF) | `pdf.html` (`src/pdf.ts`) | ✅ the web's component draws the cards; pictured one card at a time (iOS canvas size limit) |
| `utils/attachments.ts` (photos, voice notes in the PDF) | `MediaPreviews.swift`, `ChatMedia.swift`, `pdfChat.ts` | ✅ photos (≤1280 px), voice messages, video poster frames with 🎬 and length (not in the website's PDF); read from disk through `wa-embed://app/media/` · not in the court transcript |
| `whatsapp-chat-parser` 4.0.2 `parseString` | `ChatKit/Parsing/WhatsAppParser.swift` | ✅ for the library (names, counts, dates); the web code parses again itself |
| `utils/messengers/*` (Telegram, Signal, Instagram, Messenger, LINE, KakaoTalk) | `importChat.ts` in `pdf.html`, `ChatLibrary.importOther` | ✅ from the file picker, kept as a WhatsApp-style text without media · some texts still say WhatsApp · no export guides for them |
| `pages/tools/voice-message-transcription.vue` | `VoiceView`, `VoiceTranscriber.swift` (Apple's on-device speech recognition) | ✅ Pro, printed in the PDF · one language per run, no detection |
| `utils/chatFingerprint.ts` | `Chat.fingerprint` | ✅ (djb2, same seed) |
| Library and hub (`components/library/*`, `pages/chats.vue`) | `ChatLibraryStore`, `LibraryView`, `ChatMemoryViews.swift` | ✅ where you left off, who you are, what the readings found, a newer export updates its chat · no "Everything so far" list, no backup file |
| `stores/subscription.ts`, Stripe functions | `Store.swift` (StoreKit 2) | ✅ products, entitlements, updates listener, restore |
| `composables/useOneTimePurchase.ts` (`unlocksChat`) | `Store` + `ChatUnlockToken` | ✅ consumable naming its chat in `appAccountToken`; restored from the purchase history |
| `stores/wrapped/uploadAccessStore.ts` | `AccessState.wrappedChats` | ✅ 3 free chats in total (the web had 1/day) |
| `i18n/` (en, de, es, fr, it, pt) | web views: the web's own · native: `Localizable.xcstrings`, `CloudAI.xcstrings` | ✅ all six |
| `composables/useAnalytics.ts` (GA4) | `Telemetry.swift` (Firebase Analytics, same GA4 property) | ✅ the web views send the site's own events; the app logs its own under the site's names; switch in Settings |
| Sentry | — | ❌ no crash reporting |

## Paywall matrix

| Feature | Free | One-time (per chat) | Pro |
| --- | --- | --- | --- |
| Analytics (all cards) | ✅ | ✅ | ✅ |
| Chat PDF, first 100 messages, free looks, analysis pages | ✅ | ✅ | ✅ |
| Tools (counters, heatmap, inactivity, losing interest, texting first), the analysis' lenses | ✅ | ✅ | ✅ |
| Chat PDF, whole chat; court transcript, whole | — | ✅ that chat | ✅ |
| PDF Pro design (Pro looks, fonts, book layout, cover title, dedication) | preview only | ✅ that chat | ✅ |
| Wrapped | 3 different chats in total (replays free) | — | unlimited |

Rules live in `ChatKit/Access/Access.swift` (`AccessState.allows`) and are unit
tested; the app only asks `store.access.allows(...)`. What a free PDF may
show is decided by the web code (`designForAccess`), as on the website.

## Done

- XcodeGen project, iOS 27 target, Swift 6, `WhatsAnalyzeKit` package.
- Share extension `WhatsAnalyzeShare`: WhatsApp → Export Chat → WhatsAnalyze.
  It keeps only the chat text and drops it in the App Group inbox
  (`ChatInbox`); the app imports it when it comes to the foreground and opens
  it. "Open in" via document types is a second route. (A share extension
  cannot launch its app, so the user taps Done and opens WhatsAnalyze.)
- Saved chats: rename, delete, the same export kept once.
- Analytics, Wrapped and PDF as the web's own code; web views reload after
  their process is ended by the system; the hidden PDF page is recreated
  after any failure.
- StoreKit: Pro, per-chat unlock with restore, paywall.
- CI: Linux package tests, web embed smoke test in Chromium, simulator build;
  TestFlight on `main`.

## Next

1. **Large chats:** measure 100k+ message exports in all web views.
2. **On a real iPhone:** speech recognition, Apple's on-device model, a
   purchase and a cloud reading with it: the simulator has none of them.
3. **Release:** the App Store Connect checklist in the README ("Before the
   first App Store release").
4. **From the website, not in the app yet:** the summary picture of the
   statistics, the hub's "Everything so far", backups, the Ultra plan, and
   Japanese, Korean, Chinese, Hindi and Hebrew.

## Decisions taken
- Bundle id: `com.whatsanalyze.app`.
- One-time purchase: per-chat consumable (web parity).
- Wrapped: 3 different chats free in total, then Pro.
- Analytics: Firebase Analytics (`FirebaseAnalyticsCore`, no advertising ID, no tracking prompt) into the website's GA4 property as its own iOS stream, with the website's event names. No crash-reporting SDK.
