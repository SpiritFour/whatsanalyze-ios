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

    /// "12.4 MB" on this iPhone.
    var sizeText: String? {
        storedBytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
    }

    /// "84 photos · 12 videos · 30 voice messages"; nil without media.
    var mediaSummary: String? {
        guard let media, !media.isEmpty else { return nil }
        var parts: [String] = []
        if media.photos > 0 { parts.append(String(localized: "\(media.photos) photos")) }
        if media.videos > 0 { parts.append(String(localized: "\(media.videos) videos")) }
        if media.voice > 0 { parts.append(String(localized: "\(media.voice) voice messages")) }
        if parts.isEmpty, media.other > 0 { parts.append(String(localized: "\(media.other) files")) }
        return parts.joined(separator: " · ")
    }

    /// "Sep 2025 – Oct 2026 · 12.4 MB".
    var rangeAndSize: String? {
        let parts = [dateRange, sizeText].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
