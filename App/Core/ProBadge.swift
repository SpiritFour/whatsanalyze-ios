import SwiftUI

/// The PRO chip, as the web marks Pro choices and subscribers.
struct ProChip: View {
    var body: some View {
        Text("PRO")
            .font(.caption2.bold())
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Theme.accent, in: .capsule)
            .foregroundStyle(.white)
            .accessibilityLabel("Pro")
    }
}
