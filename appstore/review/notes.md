# App Review information

Paste the block into App Store Connect → version 1.0 → App Review Information
→ Notes, and attach `WhatsApp Chat with Leo.txt` (a made-up chat; zip it if Apple refuses a .txt).

- **Sign-in required:** no
- **Contact:** first name, last name, phone, email of the person who answers
  Apple. Type them in App Store Connect only; this repo is public.

```
WhatsAnalyze reads a chat the user exported from WhatsApp with WhatsApp's own "Export chat". It has no access to WhatsApp, needs no account, and is not affiliated with WhatsApp or Meta.

TRY IT WITHOUT WHATSAPP
1. Open the app and tap "Try it with a sample chat". Statistics, Wrapped, PDF, Tools and a prepared AI analysis all work on it, without an account.
2. For the live AI: save the attached file "WhatsApp Chat with Leo.txt" (invented people) to Files. In the app tap + > "Choose exported file" and pick it.

WITH A REAL CHAT
WhatsApp > open a chat > tap its name > Export chat > WhatsAnalyze in the share sheet.

AI ANALYSIS (chat > AI analysis)
- On this iPhone: Apple's on-device model, on devices with Apple Intelligence turned on. Nothing is sent.
- Cloud AI: only after the user taps its button. Next to the button the app names what is sent and to whom (our server and OpenAI or Anthropic) and shows the exact excerpts. Names, phone numbers, emails and links are replaced on the device first. Without Pro there is a free preview.
- A few features send data only when the user asks for them: AI cards and a drawn picture in Wrapped, help with a reply, and share links.

IN-APP PURCHASES
- WhatsAnalyze Pro, monthly or yearly (auto-renewable): Settings > Get WhatsAnalyze Pro.
- Full chat PDF (consumable, one chat): open a chat > PDF > "Unlock this chat".
- Restore purchases: on the paywall and in Settings.
- "Already Pro on the web?" lets existing subscribers of whatsanalyze.com use their plan (guideline 3.1.3(b)). Everything it unlocks is also sold in the app, and the app does not link to a purchase outside the App Store. It is not needed for the review.

USAGE STATISTICS
Firebase Analytics without the advertising ID and without chat content. No tracking across apps, so no tracking prompt. Settings > "Share anonymous usage" turns it off.
```
