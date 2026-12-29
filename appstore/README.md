# App Store release

Everything App Store Connect asks for, for version 1.0. This repo is public:
no phone numbers, keys or revenue in here.

| What | Where | In App Store Connect? |
| --- | --- | --- |
| Listing texts | [en-US](listing/en-US.md), [de-DE](listing/de-DE.md) | Yes, except the promotional text |
| Screenshots | `screenshots/<language>/6.3` (required) and `6.9` | Older ones without captions, 6.9" English only: replace them |
| Icon | [icon-1024.png](icon-1024.png) | Comes with the build |
| Purchases | [in-app-purchases.md](in-app-purchases.md) | Yes, ready to submit |
| Purchases' review screenshot | [review/paywall.png](review/paywall.png) | Yes |
| Notes and test chat for App Review | [review/](review/notes.md) | No |
| Privacy label | [app-privacy.md](app-privacy.md) | No |
| Category, age rating, copyright, trader status | [forms.md](forms.md) | No |

## Submit

1. App Information, App Privacy, Age Rating, Pricing and Availability: fill in
   from `forms.md` and `app-privacy.md`.
2. Version 1.0: replace the screenshots, add the promotional text and the copyright.
3. App Review Information: contact, notes and the test chat.
4. Pick the newest TestFlight build.
5. Under "In-App Purchases and Subscriptions" add **all three** products: the
   first ones can only be reviewed together with a version.
6. Add for Review → Submit.

No preview video: Apple doesn't ask for one. iPad screenshots aren't needed,
the app is iPhone only. From April 2027 Apple wants iPhone Duo screenshots for
apps built with the iOS 27.1 SDK or later.

## Change the screenshots

`screenshots/render.mjs` (its header says how to run it) puts the captions on
the screens in `screenshots/raw/<language>/`. Those are simulator screenshots
of an iPhone 18 Pro Max (1320 × 2868) with the sample chat.
