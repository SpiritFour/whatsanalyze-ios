import Foundation

/// Everything the analyzer page shows for one chat, computed once.
///
/// Port of the `Chat` class in `utils/transformChatData.js`: share of speech,
/// messages over time, by hour and weekday, fun facts per person, and the
/// word and emoji clouds. Plain values only, so it can be built off the main
/// actor and handed to SwiftUI and the PDF renderer alike.
public struct ChatAnalysis: Sendable, Hashable {
    public struct Person: Sendable, Hashable, Identifiable {
        public var id: String { name }
        public var name: String
        public var messageCount: Int
        public var wordCount: Int
        public var share: Double
        public var averageWordsPerMessage: Int
        public var uniqueWords: Int
        public var longestMessage: String
        public var topEmojis: [String]
        public var mediaCount: Int
        /// Messages per hour of day (0–23) and weekday (0 = Sunday, like JS).
        public var hourly: [Int]
        public var weekdays: [Int]
    }

    public struct Count: Sendable, Hashable, Codable, Identifiable {
        public var id: String { value }
        public var value: String
        public var count: Int
    }

    public struct MonthPoint: Sendable, Hashable, Identifiable {
        public var id: String { "\(person)-\(month.timeIntervalSince1970)" }
        public var person: String
        public var month: Date
        public var count: Int
    }

    public static let othersName = "Others"

    public var title: String
    public var totalMessages: Int
    public var totalWords: Int
    public var firstDate: Date?
    public var lastDate: Date?
    public var daysActive: Int
    public var people: [Person]
    public var timeline: [MonthPoint]
    public var topWords: [Count]
    public var topEmojis: [Count]
    public var busiestDay: (date: Date, count: Int)? { busiest.map { ($0.date, $0.count) } }

    private var busiest: Busiest?
    private struct Busiest: Sendable, Hashable { var date: Date; var count: Int }

    /// - Parameter groupAfter: people beyond this many are folded into
    ///   "Others", as the web's `groupAfter` does for big groups.
    public init(chat: Chat, groupAfter: Int = 8, calendar: Calendar = .current) {
        let messages = chat.participantMessages.sorted { $0.date < $1.date }
        title = chat.title
        totalMessages = messages.count
        firstDate = messages.first?.date
        lastDate = messages.last?.date

        var byPerson: [String: [ChatMessage]] = [:]
        for message in messages { byPerson[message.author ?? "", default: []].append(message) }
        let ranked = byPerson.sorted { $0.value.count > $1.value.count }
        var groups: [(String, [ChatMessage])] = []
        for (index, entry) in ranked.enumerated() {
            if index < groupAfter { groups.append(entry) }
            else if index == groupAfter { groups.append((Self.othersName, entry.value)) }
            else { groups[groupAfter].1 += entry.value }
        }

        var allFrequencies: [String: Int] = [:]
        var emojiFrequencies: [String: Int] = [:]
        var perDay: [Date: Int] = [:]
        var timeline: [MonthPoint] = []
        var totalWords = 0

        people = groups.map { name, list in
            var hourly = Array(repeating: 0, count: 24)
            var weekdays = Array(repeating: 0, count: 7)
            var frequencies: [String: Int] = [:]
            var emojis: [String: Int] = [:]
            var words = 0
            var media = 0
            var longest = ""
            var months: [Date: Int] = [:]

            for message in list {
                let parts = calendar.dateComponents([.hour, .weekday, .year, .month], from: message.date)
                hourly[parts.hour ?? 0] += 1
                weekdays[(parts.weekday ?? 1) - 1] += 1
                if let month = calendar.date(from: DateComponents(year: parts.year, month: parts.month)) {
                    months[month, default: 0] += 1
                }
                perDay[calendar.startOfDay(for: message.date), default: 0] += 1
                if Patterns.isMedia(message) { media += 1 }
                if message.message.count > longest.count { longest = message.message }

                let tokens = message.message.split(separator: " ")
                words += tokens.count
                for token in tokens {
                    let word = Words.normalize(token)
                    guard !Words.isNoise(word) else { continue }
                    frequencies[word, default: 0] += 1
                }
                for emoji in message.message.emojis { emojis[emoji, default: 0] += 1 }
            }

            for (word, count) in frequencies { allFrequencies[word, default: 0] += count }
            for (emoji, count) in emojis { emojiFrequencies[emoji, default: 0] += count }
            for (month, count) in months { timeline.append(MonthPoint(person: name, month: month, count: count)) }
            totalWords += words

            return Person(
                name: name,
                messageCount: list.count,
                wordCount: words,
                share: messages.isEmpty ? 0 : Double(list.count) / Double(messages.count),
                averageWordsPerMessage: list.isEmpty ? 0 : Int((Double(words) / Double(list.count)).rounded()),
                uniqueWords: frequencies.values.filter { $0 == 1 }.count,
                longestMessage: longest,
                topEmojis: emojis.sorted { $0.value > $1.value }.prefix(3).map(\.key),
                mediaCount: media,
                hourly: hourly,
                weekdays: weekdays
            )
        }

        self.totalWords = totalWords
        self.timeline = timeline.sorted { $0.month < $1.month }
        daysActive = perDay.count
        busiest = perDay.max { $0.value < $1.value }.map { Busiest(date: $0.key, count: $0.value) }
        topWords = Self.top(allFrequencies.filter { !($0.key.first?.isEmoji ?? false) }, limit: 100)
        topEmojis = Self.top(emojiFrequencies, limit: 50)
    }

    private static func top(_ counts: [String: Int], limit: Int) -> [Count] {
        counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(limit)
            .map { Count(value: $0.key, count: $0.value) }
    }

    public static func == (lhs: ChatAnalysis, rhs: ChatAnalysis) -> Bool {
        lhs.title == rhs.title && lhs.totalMessages == rhs.totalMessages && lhs.people == rhs.people
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(title)
        hasher.combine(totalMessages)
    }
}
