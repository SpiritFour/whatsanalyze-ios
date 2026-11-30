import ChatKit
import SwiftUI

/// A chat's round avatar: its initial (a group's people icon) on a colour of
/// the participant palette picked from its name.
struct ChatAvatar: View {
    let title: String
    let isGroup: Bool
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle().fill(Color(hex: ChatPalette.color(for: title.unicodeScalars.reduce(0) { $0 &+ Int($1.value) })).gradient)
            if isGroup {
                Image(systemName: "person.3.fill").font(.system(size: size * 0.3)).foregroundStyle(.white)
            } else {
                Text(initial).font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var initial: String {
        title.first(where: { $0.isLetter || $0.isNumber }).map { String($0).uppercased() } ?? "#"
    }
}

extension SavedChat {
    var isGroup: Bool { participants.count > 2 }

    /// "2,389 messages · Emma & Leo", or "· 7 people" for a group.
    var summary: String {
        let people = isGroup
            ? String(localized: "\(participants.count) people")
            : participants.joined(separator: " & ")
        return String(localized: "\(messageCount) messages · \(people)")
    }

    /// "Sep 2025 – Oct 2026".
    var dateRange: String? {
        guard let firstDate, let lastDate else { return nil }
        return "\(firstDate.formatted(.dateTime.month(.abbreviated).year())) – \(lastDate.formatted(.dateTime.month(.abbreviated).year()))"
    }
}
