import Foundation

/// The numbers behind the Wrapped story. Port of `utils/wrapped/highlights.js`
/// (version 2) without `moments.js` yet — chemistry, funniest message, bursts,
/// "left on read", marathon and latest night are listed in docs/PORTING_PLAN.md.
///
/// Days are `YYYY-MM-DD` strings of the wall clock in the export, as on the web.
public struct Highlights: Sendable, Hashable, Codable {
    public static let version = 2

    public enum Role: String, Sendable, Codable, CaseIterable {
        case nightOwl, earlyBird, novelist, minimalist, speedster, ghost
        case starter, emojiPoet, machineGun, interrogator, comedian, paparazzi

        public var emoji: String {
            switch self {
            case .nightOwl: "🦉"
            case .earlyBird: "🐦"
            case .novelist: "📚"
            case .minimalist: "🤏"
            case .speedster: "⚡"
            case .ghost: "👻"
            case .starter: "🚀"
            case .emojiPoet: "🎭"
            case .machineGun: "🔥"
            case .interrogator: "🕵️"
            case .comedian: "😂"
            case .paparazzi: "📸"
            }
        }
    }

    public enum Chronotype: String, Sendable, Codable {
        case nightOwls, earlyBirds, lunchBreakers, eveningCrew, officeHours
    }

    public struct Person: Sendable, Hashable, Codable, Identifiable {
        public var id: String { name }
        public var name: String
        public var messages: Int
        public var share: Double
        public var words: Int
        public var avgWords: Double
        public var media: Int
        public var topEmoji: String?
        public var medianReplyMin: Double?
        public var starts: Int
        public var startShare: Double
        public var nightShare: Double
        public var age: Int?
        public var ageReasons: [String]
        public var ageEmoji: String?
        public var role: Role?
        public var roleValue: Double?
        public var signatureWords: [ChatAnalysis.Count]
    }

    public struct Totals: Sendable, Hashable, Codable {
        public var messages: Int
        public var words: Int
        public var media: Int
        public var daysActive: Int
        public var daysInSpan: Int
        public var perActiveDay: Int
        public var firstDate: String
        public var lastDate: String
        public var conversations: Int
        public var topEmoji: String?
    }

    public struct DayCount: Sendable, Hashable, Codable { public var date: String; public var count: Int }
    public struct Streak: Sendable, Hashable, Codable { public var days: Int; public var start: String?; public var end: String? }
    public struct Silence: Sendable, Hashable, Codable {
        public var hours: Double; public var days: Int; public var start: String?; public var end: String?
    }

    public var year: Int
    public var isGroup: Bool
    public var peopleCount: Int
    public var totals: Totals
    public var people: [Person]
    public var hours: [Int]
    public var weekdays: [Int]
    public var peakHour: Int
    public var afterMidnightShare: Double
    public var chronotype: Chronotype
    public var busiestDay: DayCount
    public var streak: Streak
    public var silence: Silence
}

extension Highlights {
    /// The year Wrapped is about: from November on the current one, before
    /// that the previous one (`getTargetYear`).
    public static func targetYear(now: Date = .now, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.year, .month], from: now)
        return parts.month! >= 11 ? parts.year! : parts.year! - 1
    }

    /// The messages a story is about: the target year, or the chat's latest
    /// year when it has none in the target year (`filterValidMessages`).
    public static func storyMessages(of chat: Chat, year: Int = targetYear(), calendar: Calendar = .current) -> [ChatMessage] {
        let valid = chat.participantMessages.filter { !Patterns.clean($0.message).hasSuffix("is a contact.") }
        let inYear = valid.filter { calendar.component(.year, from: $0.date) == year }
        if !inYear.isEmpty { return inYear }
        guard let latest = valid.map({ calendar.component(.year, from: $0.date) }).max() else { return valid }
        return valid.filter { calendar.component(.year, from: $0.date) == latest }
    }

    public static func compute(chat: Chat, year: Int = targetYear(), calendar: Calendar = .current) -> Highlights? {
        compute(messages: storyMessages(of: chat, year: year, calendar: calendar), calendar: calendar)
    }

    public static func compute(messages: [ChatMessage], calendar: Calendar = .current) -> Highlights? {
        HighlightsBuilder(calendar: calendar).build(messages)
    }
}

// MARK: - Implementation

private let conversationGap: TimeInterval = 6 * 60 * 60
private let maxPeople = 8
private let minMessagesForProfile = 25
private let minReplies = 5

private let youngEmoji: Set<String> = ["💀", "😭", "🫠", "🥹", "✨", "🫶", "🤡", "🙃", "😩", "🤌", "🫡", "🥲", "🤭", "🫣", "🧍", "🤠", "👀", "🗿", "🫨", "🫥"]
private let oldEmoji: Set<String> = ["😂", "🤣", "👍", "😊", "😉", "🙏", "😁", "😀", "😄", "🌹", "👌", "☺", "☺️", "😘", "🙂", "💐", "😃", "😆", "🤗", "👏", "💪", "😎"]
private let youngSlang: Set<String> = ["ngl", "fr", "bruh", "slay", "sus", "lowkey", "highkey", "cringe", "rizz", "delulu", "idk", "tbh", "istg", "ong", "bestie", "vibe", "vibes", "mid", "based", "cooked"]

private let casedStart = try! NSRegularExpression(pattern: #"^[^\p{L}\p{N}]*(\p{Lu}|\p{Ll})"#)
private let stretchedLetters = try! NSRegularExpression(pattern: #"(\p{L})\1{2,}"#)
private let ellipsis = try! NSRegularExpression(pattern: #"\.{3,}|…"#)
private let periodEnd = try! NSRegularExpression(pattern: #"[^.]\.$"#)
private let sameEmojiRun = try! NSRegularExpression(pattern: #"(\p{Extended_Pictographic})\x{FE0F}?(?:\1\x{FE0F}?){2,}"#)

private func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double { min(high, max(low, value)) }
private func spread(_ value: Double, _ low: Double, _ high: Double) -> Double { clamp((value - low) / (high - low), 0, 1) * 2 - 1 }
private func round(_ value: Double, _ digits: Int = 0) -> Double {
    let factor = pow(10, Double(digits))
    return (value * factor).rounded() / factor
}

private func median(_ values: [Double]) -> Double? {
    guard !values.isEmpty else { return nil }
    let sorted = values.sorted()
    let middle = sorted.count / 2
    return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
}

private final class Tally {
    let name: String
    var messages = 0, written = 0, words = 0, media = 0, emoji = 0
    var emojiCounts: [String: Int] = [:]
    var youngEmoji = 0, oldEmoji = 0, night = 0, morning = 0, questions = 0, laughs = 0
    var periodEnds = 0, ellipses = 0, stretched = 0, emojiRuns = 0, casedStarts = 0, lowercaseStarts = 0, slang = 0
    var starts = 0
    var replyMinutes: [Double] = []
    var wordCounts: [String: Int] = [:]
    var avgBurst = 1.0
    var medianReplyMin: Double?
    var startShare = 0.0
    var role: (Highlights.Role, Double)?

    init(name: String) { self.name = name }

    func read(_ message: ChatMessage, hour: Int) {
        messages += 1
        if hour >= 23 || hour < 5 { night += 1 }
        if hour >= 5 && hour < 9 { morning += 1 }
        if Patterns.isMedia(message) { media += 1; return }
        if Patterns.isDeleted(message.message) { return }
        let text = Patterns.withoutEditMark(message.message)
        guard !text.isEmpty else { return }
        written += 1

        for symbol in text.emojis {
            emoji += 1
            emojiCounts[symbol, default: 0] += 1
            if HighlightsBuilderEmoji.young.contains(symbol) { youngEmoji += 1 }
            else if HighlightsBuilderEmoji.old.contains(symbol) { oldEmoji += 1 }
        }
        if Patterns.test(sameEmojiRun, text) { emojiRuns += 1 }
        if text.contains("?") { questions += 1 }
        if Patterns.isLaugh(text) { laughs += 1 }
        if Patterns.test(ellipsis, text) { ellipses += 1 } else if Patterns.test(periodEnd, text) { periodEnds += 1 }
        if Patterns.test(stretchedLetters, text) { stretched += 1 }
        if let match = casedStart.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let range = Range(match.range(at: 1), in: text) {
            casedStarts += 1
            let letter = text[range]
            if letter == letter.lowercased() { lowercaseStarts += 1 }
        }

        var slangHit = false
        for raw in text.split(whereSeparator: \.isWhitespace) {
            guard raw.contains(where: \.isLetter) else { continue }
            words += 1
            let lower = raw.lowercased()
            if lower.hasPrefix("http:") || lower.hasPrefix("https:") || lower.hasPrefix("www.") { continue }
            let word = Words.normalize(raw)
            guard !word.isEmpty else { continue }
            if youngSlang.contains(word) { slangHit = true }
            if word.count > 2 && !Words.isStopword(word) { wordCounts[word, default: 0] += 1 }
        }
        if slangHit { slang += 1 }
    }

    /// The age someone texts like, 13 to 79: a weighted vote of habits.
    func textingAge() -> (age: Int, reasons: [String], emoji: String?)? {
        guard written >= minMessagesForProfile else { return nil }
        let w = Double(written)
        func share(_ count: Int) -> Double { Double(count) / w }
        let avgWords = Double(words) / w
        let marked = youngEmoji + oldEmoji
        let lowercase = casedStarts > 0 ? Double(lowercaseStarts) / Double(casedStarts) : 0

        let votes: [(old: String?, young: String?, weight: Double, lean: Double)] = [
            ("emojiOld", "emojiYoung", 0.3, marked >= 5 ? Double(oldEmoji - youngEmoji) / Double(marked) : 0),
            ("longMessages", "shortMessages", 0.2, spread(avgWords, 3, 14)),
            ("fullStops", "noFullStops", 0.15, spread(share(periodEnds), 0.02, 0.3)),
            ("capitals", "lowercase", 0.15, -spread(lowercase, 0.2, 0.85)),
            ("ellipsis", nil, 0.12, clamp(share(ellipses) / 0.08, 0, 1)),
            (nil, "stretched", 0.1, -clamp(share(stretched) / 0.06, 0, 1)),
            (nil, "slang", 0.08, -clamp(share(slang) / 0.05, 0, 1)),
            ("emojiRuns", nil, 0.08, clamp(share(emojiRuns) / 0.05, 0, 1)),
        ]
        let score = votes.reduce(0) { $0 + $1.weight * $1.lean }
        let age = Int((34 + score * (score < 0 ? 26 : 36)).rounded())
        var pulls: [(id: String, pull: Double)] = []
        for vote in votes {
            let pull = vote.weight * vote.lean
            guard let id = vote.lean < 0 ? vote.young : vote.old else { continue }
            if score < 0 ? pull < -0.03 : pull > 0.03 { pulls.append((id, pull)) }
        }
        pulls.sort { abs($0.pull) > abs($1.pull) }
        let reasons = pulls.prefix(2).map(\.id)
        let pool = score < 0 ? HighlightsBuilderEmoji.young : HighlightsBuilderEmoji.old
        let emoji = emojiCounts.filter { pool.contains($0.key) }.max { $0.value < $1.value }?.key
        return (Int(clamp(Double(age), 13, 79)), Array(reasons), emoji)
    }

    func roleScores(groupSize: Int) -> [(Highlights.Role, score: Double, value: Double)] {
        let m = Double(max(messages, 1))
        func share(_ count: Int) -> Double { messages > 0 ? Double(count) / m : 0 }
        let w = Double(max(written, 1))
        let avgWords = Double(words) / w
        let fairShare = 1 / Double(max(groupSize, 2))
        return [
            (.nightOwl, share(night) / 0.22, round(share(night) * 100)),
            (.earlyBird, share(morning) / 0.22, round(share(morning) * 100)),
            (.novelist, avgWords / 16, round(avgWords)),
            (.minimalist, avgWords > 0 ? 2.6 / avgWords : 0, round(avgWords, 1)),
            (.speedster, medianReplyMin.map { 1.6 / ($0 + 0.6) } ?? 0, medianReplyMin.map { max(1, round($0)) } ?? 0),
            (.ghost, medianReplyMin.map { $0 / 75 } ?? 0, medianReplyMin.map { round($0) } ?? 0),
            (.starter, startShare / (fairShare * 1.45), round(startShare * 100)),
            (.emojiPoet, Double(emoji) / w / 1.1, round(Double(emoji) / w, 1)),
            (.machineGun, avgBurst / 3.2, round(avgBurst, 1)),
            (.interrogator, Double(questions) / w / 0.35, round(Double(questions) / w * 100)),
            (.comedian, Double(laughs) / w / 0.28, round(Double(laughs) / w * 100)),
            (.paparazzi, share(media) / 0.22, round(share(media) * 100)),
        ]
    }
}

private enum HighlightsBuilderEmoji {
    static let young = youngEmoji
    static let old = oldEmoji
}

private struct HighlightsBuilder {
    let calendar: Calendar

    func dayKey(_ date: Date) -> String {
        let p = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!)
    }

    /// Day number independent of DST, as `Date.UTC(y, m, d) / 86400000`.
    func dayNumber(_ key: String) -> Int {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let date = utc.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))!
        return Int(date.timeIntervalSince1970 / 86400)
    }

    func build(_ input: [ChatMessage]) -> Highlights? {
        let sorted = input.filter { $0.author != nil }.sorted { $0.date < $1.date }
        guard let firstMessage = sorted.first, let lastMessage = sorted.last else { return nil }

        var byName: [String: Tally] = [:]
        var hours = Array(repeating: 0, count: 24)
        var weekdays = Array(repeating: 0, count: 7)
        var perDay: [String: Int] = [:]
        var previous: ChatMessage?
        var burstAuthor: String?
        var burstLength = 0
        var burstLengths: [String: [Int]] = [:]
        var silence: (gap: TimeInterval, start: Date?, end: Date?) = (0, nil, nil)

        func closeBurst() {
            guard let author = burstAuthor else { return }
            burstLengths[author, default: []].append(burstLength)
        }

        for message in sorted {
            let author = message.author!
            let person = byName[author] ?? { let t = Tally(name: author); byName[author] = t; return t }()
            let parts = calendar.dateComponents([.hour, .weekday], from: message.date)
            let hour = parts.hour ?? 0
            person.read(message, hour: hour)
            hours[hour] += 1
            weekdays[(parts.weekday ?? 1) - 1] += 1
            perDay[dayKey(message.date), default: 0] += 1

            let gap = previous.map { message.date.timeIntervalSince($0.date) } ?? .infinity
            if gap >= conversationGap {
                person.starts += 1
            } else if previous?.author != author {
                person.replyMinutes.append(gap / 60)
            }
            if let previous, gap > silence.gap { silence = (gap, previous.date, message.date) }
            if author != burstAuthor || gap >= conversationGap {
                closeBurst()
                burstAuthor = author
                burstLength = 0
            }
            burstLength += 1
            previous = message
        }
        closeBurst()

        let total = sorted.count
        let everyone = byName.values.sorted { $0.messages > $1.messages }
        let conversations = everyone.reduce(0) { $0 + $1.starts }
        var wordTotals: [String: Int] = [:]
        for person in everyone {
            let bursts = burstLengths[person.name] ?? []
            person.avgBurst = bursts.isEmpty ? 1 : Double(bursts.reduce(0, +)) / Double(bursts.count)
            person.medianReplyMin = person.replyMinutes.count >= minReplies ? median(person.replyMinutes) : nil
            person.startShare = conversations > 0 ? Double(person.starts) / Double(conversations) : 0
            for (word, count) in person.wordCounts { wordTotals[word, default: 0] += count }
        }

        let named = Array(everyone.prefix(maxPeople))
        assignRoles(named)

        let days = perDay.keys.sorted()
        var streak = Highlights.Streak(days: 0, start: nil, end: nil)
        var run: (days: Int, start: String?, last: Int?) = (0, nil, nil)
        var busiest = Highlights.DayCount(date: days[0], count: 0)
        for key in days {
            let number = dayNumber(key)
            run = run.last.map { number - $0 == 1 } == true ? (run.days + 1, run.start, number) : (1, key, number)
            if run.days > streak.days { streak = .init(days: run.days, start: run.start, end: key) }
            if perDay[key]! > busiest.count { busiest = .init(date: key, count: perDay[key]!) }
        }

        let daysInSpan = dayNumber(dayKey(lastMessage.date)) - dayNumber(dayKey(firstMessage.date)) + 1
        let peakHour = hours.firstIndex(of: hours.max()!)!
        var emojiTotals: [String: Int] = [:]
        for person in everyone { for (emoji, count) in person.emojiCounts { emojiTotals[emoji, default: 0] += count } }

        let people = named.map { person -> Highlights.Person in
            let age = person.textingAge()
            return Highlights.Person(
                name: person.name,
                messages: person.messages,
                share: round(Double(person.messages) / Double(total), 4),
                words: person.words,
                avgWords: round(Double(person.words) / Double(max(person.written, 1)), 1),
                media: person.media,
                topEmoji: person.emojiCounts.max { $0.value < $1.value }?.key,
                medianReplyMin: person.medianReplyMin.map { round($0, 1) },
                starts: person.starts,
                startShare: round(person.startShare, 4),
                nightShare: round(Double(person.night) / Double(person.messages), 4),
                age: age?.age,
                ageReasons: age?.reasons ?? [],
                ageEmoji: age?.emoji,
                role: person.role?.0,
                roleValue: person.role?.1,
                signatureWords: signatureWords(person, totals: wordTotals, limit: 3)
            )
        }

        return Highlights(
            year: calendar.component(.year, from: lastMessage.date),
            isGroup: everyone.count > 2,
            peopleCount: everyone.count,
            totals: .init(
                messages: total,
                words: everyone.reduce(0) { $0 + $1.words },
                media: everyone.reduce(0) { $0 + $1.media },
                daysActive: days.count,
                daysInSpan: daysInSpan,
                perActiveDay: Int((Double(total) / Double(days.count)).rounded()),
                firstDate: dayKey(firstMessage.date),
                lastDate: dayKey(lastMessage.date),
                conversations: conversations,
                topEmoji: emojiTotals.max { $0.value < $1.value }?.key
            ),
            people: people,
            hours: hours,
            weekdays: weekdays,
            peakHour: peakHour,
            afterMidnightShare: round(Double((0...4).reduce(0) { $0 + hours[$1] }) / Double(total), 4),
            chronotype: chronotype(hours: hours, total: total, peakHour: peakHour),
            busiestDay: busiest,
            streak: streak,
            silence: .init(
                hours: round(silence.gap / 3600, 1),
                days: Int(silence.gap / 86400),
                start: silence.start.map(dayKey),
                end: silence.end.map(dayKey)
            )
        )
    }

    /// One role each, strongest fit first, and no two people the same role
    /// while another fits at least half as well.
    func assignRoles(_ people: [Tally]) {
        var taken = Set<Highlights.Role>()
        for person in people.sorted(by: { $0.messages > $1.messages }) where person.written >= minMessagesForProfile {
            let ranked = person.roleScores(groupSize: people.count)
                .map { ($0.0, score: min($0.score, 2), value: $0.value) }
                .sorted { $0.score > $1.score }
            let best = ranked[0]
            let role = ranked.first { !taken.contains($0.0) && $0.score >= best.score * 0.5 } ?? best
            taken.insert(role.0)
            person.role = (role.0, role.value)
        }
    }

    func signatureWords(_ person: Tally, totals: [String: Int], limit: Int) -> [ChatAnalysis.Count] {
        var scored: [(word: String, count: Int, score: Double)] = []
        for (word, count) in person.wordCounts where count >= 3 {
            let share = Double(count) / Double(totals[word] ?? count)
            scored.append((word, count, share * log(1 + Double(count))))
        }
        scored.sort { $0.score != $1.score ? $0.score > $1.score : $0.count > $1.count }
        return scored.prefix(limit).map { ChatAnalysis.Count(value: $0.word, count: $0.count) }
    }

    func chronotype(hours: [Int], total: Int, peakHour: Int) -> Highlights.Chronotype {
        let lateNight = Double([22, 23, 0, 1, 2, 3].reduce(0) { $0 + hours[$1] }) / Double(total)
        if lateNight >= 0.25 { return .nightOwls }
        switch peakHour {
        case 5...10: return .earlyBirds
        case 11...14: return .lunchBreakers
        case 17...22: return .eveningCrew
        case 23, 0...4: return .nightOwls
        default: return .officeHours
        }
    }
}
