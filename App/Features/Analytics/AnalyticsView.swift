import Charts
import ChatKit
import SwiftUI

/// The analyzer's results page (`components/charts/Results.vue`) in Swift
/// Charts: share of speech, timeline, by hour and weekday, words, emoji and
/// fun facts per person.
struct AnalyticsView: View {
    let analysis: ChatAnalysis

    private var names: [String] { analysis.people.map(\.name) }
    private var colors: [Color] {
        analysis.people.enumerated().map { index, person in
            Color(hex: person.name == ChatAnalysis.othersName ? ChatPalette.others : ChatPalette.color(for: index))
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                totals
                card("Who writes more") { shareOfSpeech }
                card("Messages over time") { timeline }
                card("By hour of day") { hourly }
                card("By weekday") { weekdays }
                card("Most used words") { WordList(words: Array(analysis.topWords.prefix(30))) }
                card("Most used emoji") { WordList(words: Array(analysis.topEmojis.prefix(20)), large: true) }
                ForEach(Array(analysis.people.enumerated()), id: \.element.id) { index, person in
                    card(LocalizedStringKey(person.name)) { FunFacts(person: person, color: colors[index]) }
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Analytics")
    }

    // MARK: Cards

    private var totals: some View {
        HStack {
            stat("\(analysis.totalMessages)", "messages")
            stat("\(analysis.totalWords)", "words")
            stat("\(analysis.daysActive)", "active days")
        }
    }

    private var shareOfSpeech: some View {
        Chart(analysis.people) { person in
            SectorMark(angle: .value("Messages", person.messageCount), innerRadius: .ratio(0.6), angularInset: 1.5)
                .foregroundStyle(by: .value("Person", person.name))
        }
        .chartForegroundStyleScale(domain: names, range: colors)
        .frame(height: 220)
    }

    private var timeline: some View {
        Chart(analysis.timeline) { point in
            LineMark(x: .value("Month", point.month, unit: .month), y: .value("Messages", point.count))
                .foregroundStyle(by: .value("Person", point.person))
                .interpolationMethod(.monotone)
        }
        .chartForegroundStyleScale(domain: names, range: colors)
        .frame(height: 220)
    }

    private var hourly: some View {
        Chart(Self.points(analysis.people, \.hourly)) { point in
            BarMark(x: .value("Hour", point.slot), y: .value("Messages", point.count))
                .foregroundStyle(by: .value("Person", point.person))
        }
        .chartXScale(domain: 0...23)
        .chartForegroundStyleScale(domain: names, range: colors)
        .frame(height: 200)
    }

    private var weekdays: some View {
        let symbols = Calendar.current.shortWeekdaySymbols
        return Chart(Self.points(analysis.people, \.weekdays)) { point in
            BarMark(x: .value("Day", symbols[point.slot]), y: .value("Messages", point.count))
                .foregroundStyle(by: .value("Person", point.person))
        }
        .chartForegroundStyleScale(domain: names, range: colors)
        .frame(height: 200)
    }

    // MARK: Helpers

    struct SlotPoint: Identifiable {
        var id: String { "\(person)-\(slot)" }
        let person: String
        let slot: Int
        let count: Int
    }

    static func points(_ people: [ChatAnalysis.Person], _ series: KeyPath<ChatAnalysis.Person, [Int]>) -> [SlotPoint] {
        var result: [SlotPoint] = []
        for person in people {
            for (slot, count) in person[keyPath: series].enumerated() {
                result.append(SlotPoint(person: person.name, slot: slot, count: count))
            }
        }
        return result
    }

    private func stat(_ value: String, _ label: LocalizedStringKey) -> some View {
        VStack {
            Text(value).font(.title2.bold().monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(.background, in: .rect(cornerRadius: 16))
    }

    private func card(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.background, in: .rect(cornerRadius: 16))
    }
}

/// Words or emoji with their counts, biggest first. A word cloud
/// (`utils/wordCloud.js`) is on the porting plan; this is its readable stand-in.
private struct WordList: View {
    let words: [ChatAnalysis.Count]
    var large = false

    var body: some View {
        let maxCount = Double(words.first?.count ?? 1)
        FlowLayout(spacing: 8) {
            ForEach(words) { word in
                HStack(spacing: 4) {
                    Text(word.value)
                        .font(large ? .title2 : .system(size: 13 + 9 * Double(word.count) / maxCount, weight: .semibold))
                    Text("\(word.count)").font(.caption2).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.brand.opacity(0.1), in: .capsule)
            }
        }
    }
}

private struct FunFacts: View {
    let person: ChatAnalysis.Person
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            row("Messages", "\(person.messageCount)")
            row("Words", "\(person.wordCount)")
            row("Words per message", "\(person.averageWordsPerMessage)")
            row("Words used only once", "\(person.uniqueWords)")
            row("Media sent", "\(person.mediaCount)")
            if !person.topEmojis.isEmpty {
                row("Favourite emoji", person.topEmojis.joined(separator: " "))
            }
            if !person.longestMessage.isEmpty {
                Text("Longest message").font(.subheadline.bold())
                Text(person.longestMessage)
                    .font(.footnote)
                    .lineLimit(6)
                    .foregroundStyle(.secondary)
            }
        }
        .overlay(alignment: .topTrailing) {
            Circle().fill(color).frame(width: 12, height: 12)
        }
    }

    private func row(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).bold().monospacedDigit()
        }
    }
}

/// Wraps its children onto as many lines as they need.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if !rows[rows.count - 1].indices.isEmpty, rows[rows.count - 1].width + spacing + size.width > width {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}
