import SwiftUI

/// "Already Pro on the web?", under the paywall's subscribe button: a
/// whatsanalyze.com subscriber unlocks the app with a code sent to their
/// email (`WebUnlockView`). It only signs in what was bought on the website;
/// it never links to buying there.
///
/// (The paywall rework names this view as its slot for the link: the same
/// name, so either can land first.)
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
        .accessibilityIdentifier("paywall-web-unlock")
        .sheet(isPresented: $unlocking) {
            NavigationStack { WebUnlockView() }
        }
    }
}
