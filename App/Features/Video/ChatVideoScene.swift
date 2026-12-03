import ChatKit
import SwiftUI

/// One scene of the chat video, drawn as a 9:16 frame (540 × 960 points; the
/// exporter renders it at 2×): the scene's caption, then its messages up to
/// the one it is about, which is highlighted.
struct ChatVideoScene: View {
    static let size = CGSize(width: 540, height: 960)

    let title: String
    let caption: String?
    /// Oldest first; the last one is the highlight.
    let messages: [ChatMessage]
    let showsAuthors: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Theme.inkInvertMuted)
                .lineLimit(1)
            if let caption {
                Text(caption)
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(Theme.inkInvert)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(messages.enumerated()), id: \.offset) { position, message in
                    bubble(message, highlighted: position == messages.count - 1)
                }
            }
        }
        .padding(36)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(LinearGradient(colors: [Theme.surfaceDark, Theme.accentDark], startPoint: .top, endPoint: .bottom))
        .clipped()
    }

    private func bubble(_ message: ChatMessage, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if showsAuthors, let author = message.author {
                Text(author)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(highlighted ? Theme.inkInvert : Theme.accentLight)
            }
            Text(message.message)
                .font(.system(size: 22))
                .foregroundStyle(highlighted ? Theme.ink : Theme.inkInvert)
                .lineLimit(6)
            Text(message.date, format: .dateTime.hour().minute())
                .font(.system(size: 14))
                .foregroundStyle(highlighted ? Theme.inkMuted : Theme.inkInvertFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(highlighted ? Theme.accentLight : Theme.inkInvert.opacity(0.1), in: .rect(cornerRadius: 18))
    }
}
