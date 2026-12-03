import SwiftUI

/// SLOT — "Already Pro on the web?", at the bottom of the paywall, outside
/// StoreKit's store view, so it is there while the plans load and when they
/// can't (offline, another region). It brings its own padding.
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
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(.bar)
            .accessibilityHidden(true)
        #endif
    }
}
