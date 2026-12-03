import SwiftUI

/// "Already Pro on the web?", at the bottom of the paywall, outside
/// StoreKit's store view, so it is there while the plans load and when they
/// can't (offline, another region). It brings its own padding. A
/// whatsanalyze.com subscriber unlocks the app with a code sent to their
/// email (`WebUnlockView`). It only signs in what was bought on the website;
/// it never links to buying there.
struct AlreadyProOnWebLink: View {
    @State private var unlocking = false

    var body: some View {
        Button {
            unlocking = true
        } label: {
            Text("Already Pro on the web?", tableName: "CloudAI")
                .font(.footnote.weight(.semibold))
                .underline()
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.bar)
        .accessibilityIdentifier("paywall-web-unlock")
        .sheet(isPresented: $unlocking) {
            NavigationStack { WebUnlockView() }
        }
    }
}
