import SwiftUI

/// How to get a chat from WhatsApp into the app: the start page before the
/// first chat, and the help sheet afterwards.
struct ExportGuide: View {
    var onChooseFile: () -> Void
    var onSample: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            header
            steps
            actions
            privacy
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 22)
                    .fill(Color.brand.gradient)
                    .frame(width: 76, height: 76)
                Image(systemName: "bubble.left.and.text.bubble.right.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.white)
            }
            Text("Add your first chat")
                .font(.largeTitle.bold())
            Text("Send a chat from WhatsApp to WhatsAnalyze and get its statistics, a PDF of the whole conversation and your Wrapped story.")
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }

    private var steps: some View {
        VStack(spacing: 0) {
            GuideStep(number: 1, symbol: "message.fill", title: "Open the chat in WhatsApp",
                      detail: "Any one-to-one chat or group.")
            GuideStep(number: 2, symbol: "info.circle.fill", title: "Tap the chat's name at the top",
                      detail: "This opens the contact or group info.")
            GuideStep(number: 3, symbol: "square.and.arrow.up.fill", title: "Scroll down and tap **Export Chat**",
                      detail: "Choose **Without Media** — it's faster, and the analysis doesn't need photos.")
            GuideStep(number: 4, symbol: "app.badge.checkmark.fill", title: "Pick **WhatsAnalyze** in the share sheet",
                      detail: "Not in the row of apps? Swipe to the end, tap **More** and switch WhatsAnalyze on.",
                      isLast: true)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button(action: onChooseFile) {
                Label("Choose an exported file", systemImage: "folder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Button(action: onSample) {
                Label("Try it with a sample chat", systemImage: "sparkles")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)

            Text("Already saved an export to Files? Choose the .zip or .txt file.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var privacy: some View {
        Label {
            Text("Your chats never leave this iPhone. Everything is analysed on the device — nothing is uploaded.")
        } icon: {
            Image(systemName: "lock.shield.fill").foregroundStyle(.brand)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}

private struct GuideStep: View {
    let number: Int
    let symbol: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    var isLast = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(Color.brand.opacity(0.15))
                    Image(systemName: symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.brand)
                }
                .frame(width: 38, height: 38)
                if !isLast {
                    Rectangle()
                        .fill(Color.brand.opacity(0.25))
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Step \(number)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.brand)
                Text(title).font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, isLast ? 0 : 20)
            Spacer(minLength: 0)
        }
    }
}
