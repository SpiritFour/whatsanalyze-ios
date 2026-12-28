# The cloud AI and Pro from the website

The AI screen (`App/Features/AI/AIView.swift`, WebEmbed `ai.html`) offers the
website's two ways to read a chat, as whatsanalyze.com/tools/ai-chat-analyzer
does:

- **Anonymized cloud AI** (recommended): the website's Cloud Functions and
  model. Without Pro, the free preview (the verdict and a taste of each
  section, the rest locked, a few free coach replies); with Pro, the full
  reading and the coach.
- **On this iPhone**: Apple's on-device model (`OnDeviceModel`). Nothing
  leaves the iPhone. Needs Apple Intelligence; the card says when it can't run.

The AI tools "What should I reply?" and "Same fight again?" (Tools →
Situations) open the same screen with the website's question for them ("How
could we communicate better?"), and for reply help the coach on reply help.

## What leaves the iPhone

Only when the reader taps the cloud button, and only this:

- the digest the website's own `utils/ai/digest.js` builds on the device:
  excerpts of the chat with everyone renamed "Person A", "Person B"…, and
  phone numbers, emails, links and IBANs removed; message counts and the
  first and last date;
- the reader's question and what they add about the chat, anonymized the
  same way; for the coach, their messages to it;
- short findings from earlier readings of the chat, anonymized the same way
  (the chat's menu → "What we know so far" shows and removes them);
- the app's language, `client: "ios"`, and the Pro proof (below).

Also only on the reader's tap: a reading's or Wrapped's drawn picture
(`createShareImage`: roles in placeholders, for Wrapped anonymized excerpts,
drawn by OpenAI), Wrapped's AI cards (`createWrappedSlides`), and share links
(`storeShare`: the reading or story encrypted, its key only in the link; a
Pro picture as the link's preview is public for 30 days,
`publishSharePicture`).

The page shows exactly that JSON under "See exactly what the cloud AI would
receive" before anything is sent. It goes to the website's Cloud Functions
(Google Cloud, us-central1) and on to the AI provider (OpenAI or Anthropic,
as `AI_MODEL` says there). The functions don't store it; OpenAI is called with
`store: false`. Real names are put back on the device.

The unlock sends the email address typed in, once, to get a code.

## Pro

`Store.access.isPro` is App Store Pro **or** Pro from the website (`Store.webPro`).

- **App Store Pro** (`com.whatsanalyze.pro.month` / `.yearly`): every cloud
  call carries the current subscription's StoreKit 2 signed transaction
  (`CloudAI.appStoreProTransaction`). The website verifies it with Apple's
  library against Apple's root certificate (web repo,
  `functions/src/appstore/`).
- **Pro from the website**: "Already Pro on the web?" in Settings and on the
  paywall (`WebUnlockView`): email → 6-digit code by email → an entitlement
  token kept in the keychain (`WebPro`), refreshed at launch and when the app
  comes back. Web → app only. No account.

Either way the daily cloud allowance is the website's (10 a day). The Pro
proof never enters the web view: the page asks the app (`cloud` message,
`src/shims/cloudModel.ts`), and Swift adds it (`App/Core/Cloud/CloudAI.swift`).

Release builds call the live project's functions, Debug builds the dev
project's (`CloudFunctions.baseURL`), which also accepts purchases made with
the StoreKit configuration file.

The calls are Firebase's callable protocol over plain HTTPS, not the
Firebase SDK. The app's Firebase (whatsanalyze-ios#3) is FirebaseAnalyticsCore
only, with the same split (Debug → whatsanalyze-wrapped, Release →
whatsanalyze-80665). The Functions SDK would be one more package product for
nothing yet; it becomes worth it if App Check is turned on for the functions,
and then only `CloudFunctions.call` changes.

## App Store privacy label

It said "Data Not Collected". With the cloud AI and the unlock, declare
(none used for tracking, none for advertising):

| Data type | Why | Linked to the user? |
| --- | --- | --- |
| User Content → Other User Content (anonymized chat excerpts, questions, coach messages) | App Functionality: sent to write the reading. Not stored by us, but the AI provider may keep API data for abuse monitoring for a limited time, which Apple counts as collected. | No |
| Contact Info → Email Address | App Functionality: the unlock's code is mailed to it. The mail queue keeps the address. | Yes (it finds the website subscription) |
| Purchases → Purchase History | App Functionality: the App Store transaction is checked on our server; the daily allowance is counted per original transaction id. | No |

The IP address is only used, hashed with the day, to rate-limit free
previews and the unlock. Apple doesn't ask about that. The analytics in
whatsanalyze-ios#3 add their own rows.

## Testing against the Firebase emulator

`UITests/CloudAITests.swift` walks it all against the website's functions in
the emulator. It is skipped when the emulators aren't running, as on CI.

1. In the web repo, `functions/.secret.local` with test values for
   `APP_ENTITLEMENT_SECRET`, `APPSTORE_PRIVATE_KEY=none`, `AI_API_KEY` and the
   other secrets the functions name.
2. Start Firestore on 127.0.0.1:8085 and the functions on 127.0.0.1:5001,
   with `FIRESTORE_EMULATOR_HOST=127.0.0.1:8085` set for the functions. For a
   reading without spending on the model, `OPENAI_BASE_URL` can point at a
   stand-in that answers the Responses API.
3. `scripts/sim.sh test`. The test passes
   `-CloudFunctionsBaseURL http://127.0.0.1:5001/whatsanalyze-wrapped/us-central1`
   to the app, adds a made-up subscription for `ios.uitest@example.com`, and
   reads the code from the email queued in the emulator.

A purchase can't be made in a UI test here: the tests' StoreKit is the App
Store sandbox (it needs a sandbox Apple Account), not the configuration file.
