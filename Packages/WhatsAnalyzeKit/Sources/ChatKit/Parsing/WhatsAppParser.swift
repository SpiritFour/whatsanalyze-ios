import Foundation

/// One line of a chat as WhatsApp exported it.
///
/// `author` is nil for WhatsApp's own notices ("X added Y", the encryption
/// notice), the same convention as `whatsapp-chat-parser` on the web.
public struct ChatMessage: Sendable, Hashable, Codable {
    public var date: Date
    public var author: String?
    public var message: String
    /// The attached file's name, when the line references one.
    public var attachment: String?

    public init(date: Date, author: String?, message: String, attachment: String? = nil) {
        self.date = date
        self.author = author
        self.message = message
        self.attachment = attachment
    }
}

/// A faithful port of `whatsapp-chat-parser` 4.0.2 (`parseString`), which the
/// web app parses every export with. Keeping the exact regular expressions and
/// the day/month heuristics means a chat yields the same messages on the web
/// and in the app, which is what makes their numbers comparable.
///
/// Dates are built in the device's time zone from the wall clock written in
/// the file, exactly as the JavaScript `new Date(y, m, d, h, min, s)` does.
public enum WhatsAppParser {
    public struct Options: Sendable {
        /// Force the order of day and month; nil guesses it from the file.
        public var daysFirst: Bool?
        public var parseAttachments: Bool
        public var calendar: Calendar

        public init(daysFirst: Bool? = nil, parseAttachments: Bool = true, calendar: Calendar = .current) {
            self.daysFirst = daysFirst
            self.parseAttachments = parseAttachments
            self.calendar = calendar
        }
    }

    // MARK: Regular expressions, verbatim from the library

    private static let dateTime =
        #"^(?:‎|‏)*\[?(\d{1,4}[-/.]\s?\d{1,4}[-/.]\s?\d{1,4})[,.]?\s\D*?(\d{1,2}[.:]\d{1,2}(?:[.:]\d{1,2})?)(?:\s([ap]\.?\s?m\.?))?\]?(?:\s-|:)?\s"#

    private static let userLine = try! NSRegularExpression(
        pattern: dateTime + #"(.+?):\s([\s\S]*)"#, options: [.caseInsensitive])
    private static let systemLine = try! NSRegularExpression(
        pattern: dateTime + #"([\s\S]+)"#, options: [.caseInsensitive])
    private static let attachmentPattern = try! NSRegularExpression(
        pattern: #"^(?:‎|‏)*(?:<.+:(.+)>|([\w-]+\.\w+)\s[(<].+[)>])"#)

    // MARK: Public API

    public static func parse(_ text: String, options: Options = Options()) -> [ChatMessage] {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" || $0 == "\r" || $0 == "\r\n" })
            .map(String.init)
        return parseMessages(groupLines(lines), options: options)
    }

    // MARK: Steps

    private struct RawLine {
        var system: Bool
        var text: String
    }

    private struct RawMessage {
        var date: String
        var time: String
        var ampm: String?
        var author: String?
        var message: String
    }

    /// Lines that do not start with a date belong to the message above them.
    private static func groupLines(_ lines: [String]) -> [RawLine] {
        var result: [RawLine] = []
        for line in lines {
            if matches(userLine, line) {
                result.append(RawLine(system: false, text: line))
            } else if matches(systemLine, line) {
                result.append(RawLine(system: true, text: line))
            } else if !result.isEmpty {
                result[result.count - 1].text += "\n" + line
            }
        }
        return result
    }

    private static func parseMessages(_ lines: [RawLine], options: Options) -> [ChatMessage] {
        let raw: [RawMessage] = lines.compactMap { line in
            if line.system {
                guard let g = groups(systemLine, line.text, count: 4) else { return nil }
                return RawMessage(date: g[0]!, time: g[1]!, ampm: g[2], author: nil, message: g[3] ?? "")
            }
            guard let g = groups(userLine, line.text, count: 5) else { return nil }
            return RawMessage(date: g[0]!, time: g[1]!, ampm: g[2], author: g[3], message: g[4] ?? "")
        }

        var daysFirst = options.daysFirst
        if daysFirst == nil {
            var seen = Set<String>()
            var numeric: [[Int]] = []
            for message in raw where seen.insert(message.date).inserted {
                numeric.append(orderDateComponents(message.date).map { Int($0) ?? 0 })
            }
            daysFirst = DateOrder.daysFirst(numeric)
        }

        return raw.compactMap { message in
            let parts = orderDateComponents(message.date)
            var day: String, month: String
            let year = parts[2]
            if daysFirst == false {
                month = parts[0]; day = parts[1]
            } else {
                day = parts[0]; month = parts[1]
            }
            let fullYear = String("2000".prefix(max(0, 4 - year.count))) + year
            month = month.leftPadded(to: 2)
            day = day.leftPadded(to: 2)

            let time24 = message.ampm.map { convertTime12to24(message.time, ampm: normalizeAMPM($0)) } ?? message.time
            let hms = normalizeTime(time24).split(whereSeparator: { $0 == ":" || $0 == "." }).map { Int($0) ?? 0 }

            var components = DateComponents()
            components.year = Int(fullYear)
            components.month = Int(month)
            components.day = Int(day)
            components.hour = hms[safe: 0] ?? 0
            components.minute = hms[safe: 1] ?? 0
            components.second = hms[safe: 2] ?? 0
            guard let date = options.calendar.date(from: components) else { return nil }

            var parsed = ChatMessage(date: date, author: message.author, message: message.message)
            if options.parseAttachments, let g = groups(attachmentPattern, message.message, count: 2) {
                parsed.attachment = (g[0] ?? g[1])?.trimmingCharacters(in: .whitespaces)
            }
            return parsed
        }
    }

    /// Splits "26/08/19" into its parts, the longest (the year) last.
    static func orderDateComponents(_ date: String) -> [String] {
        let parts = date.split(whereSeparator: { "-/.".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 3 else { return parts + Array(repeating: "0", count: max(0, 3 - parts.count)) }
        let (a, b, c) = (parts[0], parts[1], parts[2])
        let longest = max(a.count, b.count, c.count)
        if c.count == longest { return [a, b, c] }
        if b.count == longest { return [a, c, b] }
        return [b, c, a]
    }

    static func convertTime12to24(_ time: String, ampm: String) -> String {
        var parts = time.split(whereSeparator: { $0 == ":" || $0 == "." }).map(String.init)
        guard parts.count >= 2 else { return time }
        if parts[0] == "12" { parts[0] = "00" }
        if ampm == "PM" { parts[0] = String((Int(parts[0]) ?? 0) + 12) }
        return parts.count > 2 ? "\(parts[0]):\(parts[1]):\(parts[2])" : "\(parts[0]):\(parts[1])"
    }

    static func normalizeTime(_ time: String) -> String {
        let parts = time.split(whereSeparator: { $0 == ":" || $0 == "." }).map(String.init)
        return "\(parts[safe: 0, default: "0"].leftPadded(to: 2)):\(parts[safe: 1, default: "00"]):\(parts[safe: 2, default: "00"])"
    }

    static func normalizeAMPM(_ value: String) -> String {
        value.filter { "apmAPM".contains($0) }.uppercased()
    }

    // MARK: Regex helpers

    private static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private static func groups(_ regex: NSRegularExpression, _ text: String, count: Int) -> [String?]? {
        guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1...count).map { index in
            let range = match.range(at: index)
            guard range.location != NSNotFound, let swiftRange = Range(range, in: text) else { return nil }
            return String(text[swiftRange])
        }
    }
}

/// The library's three heuristics for "is 03/04 the 3rd of April or March 4th".
enum DateOrder {
    static func daysFirst(_ dates: [[Int]]) -> Bool? {
        if let answer = byImpossibleValues(dates) { return answer }
        if let answer = byDecreasingValues(dates) { return answer }
        return byChangeFrequency(dates)
    }

    /// A first number above 12 can only be a day; a second one only a day too.
    static func byImpossibleValues(_ dates: [[Int]]) -> Bool? {
        if dates.contains(where: { $0[0] > 12 }) { return true }
        if dates.contains(where: { $0[1] > 12 }) { return false }
        return nil
    }

    /// Within one year, the month never goes down: whichever part does is the day.
    static func byDecreasingValues(_ dates: [[Int]]) -> Bool? {
        var byYear: [Int: [[Int]]] = [:]
        var order: [Int] = []
        for date in dates {
            if byYear[date[2]] == nil { order.append(date[2]) }
            byYear[date[2], default: []].append(date)
        }
        let answers: [Bool?] = order.map { year in
            let group = byYear[year]!
            let pairs = zip(group, group.dropFirst())
            if pairs.contains(where: { $1[0] - $0[0] < 0 }) { return true }
            if pairs.contains(where: { $1[1] - $0[1] < 0 }) { return false }
            return nil
        }
        if answers.contains(true) { return true }
        if answers.contains(false) { return false }
        return nil
    }

    /// Days change more often than months.
    static func byChangeFrequency(_ dates: [[Int]]) -> Bool? {
        var first = 0, second = 0
        for (previous, current) in zip(dates, dates.dropFirst()) {
            first += abs(current[0] - previous[0])
            second += abs(current[1] - previous[1])
        }
        if first > second { return true }
        if first < second { return false }
        return nil
    }
}

extension String {
    func leftPadded(to length: Int, with pad: Character = "0") -> String {
        count >= length ? self : String(repeating: pad, count: length - count) + self
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }

    subscript(safe index: Int, default fallback: Element) -> Element {
        indices.contains(index) ? self[index] : fallback
    }
}
