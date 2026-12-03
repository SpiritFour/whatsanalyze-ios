# WhatsAnalyze for iOS

Native iOS 27+ app of [whatsanalyze.com](https://whatsanalyze.com): analytics,
chat-to-PDF and Wrapped for WhatsApp exports, computed entirely on the device.

See **[docs/PORTING_PLAN.md](docs/PORTING_PLAN.md)** for what is ported, what is
next, and how features are gated (Pro subscription or one-time purchase).

## Layout

```
project.yml                      XcodeGen spec (the .xcodeproj is generated, not committed)
Config/App.xcconfig              bundle id / team defaults; CI adds Config/Signing.xcconfig
App/                             SwiftUI app
  App/                           entry point, root navigation
  Core/                          ChatLibrary, StoreKit store, WebEmbed (web views)
  Features/Library|Chat|Analytics|PDF|Wrapped|Paywall
ShareExtension/                  "WhatsAnalyze" in WhatsApp's Export Chat share sheet
Shared/                          code in both the app and the extension (App Group paths)
WebEmbed/                        the web app's own analysis, Wrapped and PDF code,
                                 bundled for the app's web views (see its README)
Packages/WhatsAnalyzeKit/        Foundation-only Swift package, runs on Linux too
  Sources/ChatKit/Parsing        WhatsApp parser (port of whatsapp-chat-parser), zip reading,
                                 chat fingerprint
  Sources/ChatKit/PDF            the PDF tool's options and looks (from chatStyles.ts)
  Sources/ChatKit/Access         paywall rules, chat-unlock purchase token
  Sources/ChatKit/Library        saved chats and the share-extension inbox
.github/workflows/ci.yml         package tests on Linux, web embed smoke test, simulator build
.github/workflows/testflight.yml archive with Xcode 27, upload to TestFlight
```

The analysis, the Wrapped story and the chat PDF are the web app's own code
(`WebEmbed/`), so they look and count exactly as on whatsanalyze.com. The
native side is the library, the share extension, the PDF options and the
paywall.

## Develop

```bash
brew install xcodegen
xcodegen generate
open WhatsAnalyze.xcodeproj
```

Set your team once in `Config/Signing.xcconfig` (git-ignored):

```
DEVELOPMENT_TEAM = ABCDE12345
APP_BUNDLE_ID = com.whatsanalyze.app
```

The scheme's Run action uses `App/Resources/WhatsAnalyze.storekit`, so purchases
work in the simulator without App Store Connect: the German storefront, Pro
at €9.99/month (first month €4.99) or €59.99/year, a chat's PDF at €7.99. The
paywall works out "€5/month · Save 50%" from these products, never from
numbers in the code. UI tests run without it and get the App Store sandbox's
products instead.

Package tests (macOS or Linux):

```bash
swift test --package-path Packages/WhatsAnalyzeKit
```

## TestFlight

`.github/workflows/testflight.yml` runs on every push to `main` (and by hand).
It signs automatically through an App Store Connect API key, so no certificates
or provisioning profiles have to be stored in GitHub.

Repository **secrets**:

| Secret | What |
| --- | --- |
| `APP_STORE_CONNECT_KEY_ID` | Key ID of an App Store Connect API key (Users and Access → Integrations → App Store Connect API). Role **Admin** — cloud-managed distribution signing needs it. |
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID shown on the same page. |
| `APP_STORE_CONNECT_PRIVATE_KEY` | Contents of the downloaded `AuthKey_XXXX.p8` (pasted as is, or base64). |
| `APPLE_TEAM_ID` | 10-character Team ID (developer.apple.com → Membership). |

Optional repository **variables**: `APP_BUNDLE_ID` (default
`com.whatsanalyze.app`), `MACOS_RUNNER` (default `xcode-27`, GitHub's Xcode 27 image).

Before the first upload, create the app in App Store Connect with that bundle
id. The build number is the workflow run number.
