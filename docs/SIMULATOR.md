# Checking the app on a simulator

You can build, run and check the app on a Mac without signing, a phone or
TestFlight. Claude sessions can do the same.

You need Xcode 27 with an iOS 27 simulator, plus
`brew install xcodegen xcbeautify` and Node 22 (for `WebEmbed/`). Keep the
clone out of iCloud-synced folders, for example in `~/Developer`.

```bash
scripts/sim.sh run          # build (no signing), install, launch
scripts/sim.sh test         # UI smoke tests, screenshots in build/sim/screenshots
scripts/sim.sh import ../whatsanalyze/tests/fixtures/chat_example.txt
scripts/sim.sh screenshot   # the simulator's screen, to build/sim/
```

- **`test`** installs the app fresh and walks through the sample chat:
  analysis, the PDF screen, Wrapped's start screen, the paywall, then the
  story (`UITests/SmokeTests.swift`). Each screen is saved as a screenshot.
  Look at them: a test can pass while a screen looks wrong.
- **`import`** puts a chat where the share extension puts one (the Inbox).
  The app takes it in when it comes to the front, as after "Export chat" in
  WhatsApp. Use made-up chats only, such as the web repo's `tests/fixtures/`.
- **`SIM_DEVICE`** picks a simulator by name or UDID. By default the script
  uses a booted iPhone, else the first iPhone on the newest iOS.

On pull requests, CI runs `scripts/sim.sh test` after the simulator build and
uploads the screenshots as the `ui-smoke-tests` artifact. Pushes to `main`
and the TestFlight workflow are unchanged.

What this doesn't cover: purchases (the paywall is only opened), Apple
Intelligence (the simulator has none), and the share sheet from WhatsApp
itself. Check those on a device.
