import SwiftUI

/// SLOT — "Already Pro on the web?", under the paywall's list of what Pro
/// includes, outside the part StoreKit loads, so it works offline too.
///
/// Someone who subscribes on whatsanalyze.com unlocks the app with a code
/// sent to their email. That flow is built separately (the cloud AI and
/// web-subscriber unlock work); it replaces this view's body with its link,
/// and nothing else in the paywall needs to change.
///
/// (StoreKit also has a built-in spot for this, `.subscriptionStoreSignInAction`,
/// which adds a "Sign In" button next to Restore; either fits.)
///
/// Until then a Debug build marks the spot, so screenshots show where the
/// link goes; a Release build (TestFlight, the App Store) shows nothing.
struct AlreadyProOnWebLink: View {
    var body: some View {
        #if DEBUG
        Text(verbatim: "Slot: “Already Pro on the web?” link")
            .font(.footnote.monospaced())
            .foregroundStyle(.orange)
            .padding(.vertical, 6)
            .padding(.horizontal, 12)
            .overlay(Capsule().strokeBorder(.orange, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            .accessibilityHidden(true)
        #endif
    }
}
