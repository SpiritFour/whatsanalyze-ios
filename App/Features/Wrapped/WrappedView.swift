import Charts
import ChatKit
import SwiftUI

/// The Wrapped story (`pages/wrapped/results.vue`): full-screen slides built
/// from what this chat has to tell, a slide left out when its numbers are
/// missing. Phase 1 ports Cover, Total, Clock, Podium, Texting age, Roles,
/// Records and Finale; the rest are on the porting plan.
struct WrappedView: View {
    let chat: Chat
    let highlights: Highlights
    let topEmojis: [ChatAnalysis.Count]

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var unlocked = false
    @State private var showingPaywall = false

    private var slides: [Slide] {
        var list: [Slide] = [.cover, .total, .clock]
        if !topEmojis.isEmpty { list.append(.podium) }
        if highlights.people.contains(where: { $0.age != nil }) { list.append(.textingAge) }
        if highlights.people.contains(where: { $0.role != nil }) { list.append(.roles) }
        list += [.records, .finale]
        return list
    }

    enum Slide: Hashable { case cover, total, clock, podium, textingAge, roles, records, finale }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "#0f766e"), Color(hex: "#312e81")], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            if unlocked {
                TabView(selection: $index) {
                    ForEach(Array(slides.enumerated()), id: \.offset) { offset, slide in
                        SlideView(slide: slide, chat: chat, highlights: highlights, topEmojis: topEmojis)
                            .tag(offset)
                            .padding(24)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
            } else {
                gate
            }
        }
        .foregroundStyle(.white)
        .overlay(alignment: .topTrailing) {
            Button("Close", systemImage: "xmark.circle.fill") { dismiss() }
                .labelStyle(.iconOnly)
                .font(.title)
                .padding()
        }
        .onAppear(perform: checkAccess)
        .sheet(isPresented: $showingPaywall, onDismiss: checkAccess) {
            NavigationStack { PaywallView(reason: "Unwrap as many chats as you like") }
        }
    }

    /// Three different chats for free, then Pro (`Feature.freeWrappedChats`).
    private func checkAccess() {
        guard !unlocked else { return }
        let fingerprint = chat.fingerprint
        if store.access.allows(.wrapped(chatFingerprint: fingerprint)) {
            store.markWrapped(chatFingerprint: fingerprint)
            unlocked = true
        }
    }

    private var gate: some View {
        VStack(spacing: 16) {
            Text("🎁").font(.system(size: 72))
            Text("You've unwrapped your \(Feature.freeWrappedChats) free chats").font(.title.bold())
                .multilineTextAlignment(.center)
            Text("Those stay free to replay. Get Pro to unwrap every other chat.")
                .multilineTextAlignment(.center)
            Button("Get Pro") { showingPaywall = true }
                .buttonStyle(.borderedProminent)
                .tint(.white)
                .foregroundStyle(.black)
        }
        .padding(32)
    }
}

private struct SlideView: View {
    let slide: WrappedView.Slide
    let chat: Chat
    let highlights: Highlights
    let topEmojis: [ChatAnalysis.Count]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer()
            content
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var content: some View {
        switch slide {
        case .cover:
            Text(verbatim: "\(highlights.year)").font(.system(size: 96, weight: .black))
            Text(chat.title).font(.largeTitle.bold())
            Text("Your year in this chat").font(.title3)
        case .total:
            Text("Together you sent").font(.title2)
            Text(highlights.totals.messages.formatted()).font(.system(size: 72, weight: .black)).monospacedDigit()
            Text("messages on \(highlights.totals.daysActive) days — \(highlights.totals.perActiveDay) a day when you talked.")
                .font(.title3)
        case .clock:
            Text("Your peak hour").font(.title2)
            Text(hourLabel(highlights.peakHour)).font(.system(size: 64, weight: .black))
            Chart(Array(highlights.hours.enumerated()), id: \.offset) { hour, count in
                BarMark(x: .value("Hour", hour), y: .value("Messages", count))
                    .foregroundStyle(hour == highlights.peakHour ? Color.white : Color.white.opacity(0.4))
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 160)
        case .podium:
            Text("Your most used emoji").font(.title2)
            HStack(alignment: .bottom, spacing: 16) {
                ForEach(Array(topEmojis.prefix(3).enumerated()), id: \.offset) { place, emoji in
                    VStack {
                        Text(emoji.value).font(.system(size: place == 0 ? 80 : 56))
                        Text(emoji.count.formatted()).font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        case .textingAge:
            Text("You text like you are…").font(.title2)
            ForEach(highlights.people.filter { $0.age != nil }) { person in
                HStack {
                    Text(person.name).font(.title3.bold())
                    Spacer()
                    Text("\(person.age ?? 0)").font(.system(size: 44, weight: .black))
                    if let emoji = person.ageEmoji { Text(emoji).font(.largeTitle) }
                }
            }
        case .roles:
            Text("Everyone has a role").font(.title2)
            ForEach(highlights.people.filter { $0.role != nil }) { person in
                HStack {
                    Text(person.role?.emoji ?? "").font(.largeTitle)
                    VStack(alignment: .leading) {
                        Text(person.name).font(.title3.bold())
                        Text(roleName(person.role!)).font(.headline).opacity(0.8)
                    }
                }
            }
        case .records:
            Text("Records").font(.title2)
            record("Longest streak", "\(highlights.streak.days) days")
            record("Busiest day", "\(highlights.busiestDay.count) messages")
            record("Longest silence", "\(highlights.silence.days) days")
            if let emoji = highlights.totals.topEmoji { record("Top emoji", emoji) }
        case .finale:
            Text("That was \(String(highlights.year))").font(.largeTitle.bold())
            Text("Made with WhatsAnalyze — on your iPhone, without uploading a word.")
                .font(.title3)
        }
    }

    private func record(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(label).font(.title3)
            Spacer()
            Text(value).font(.title2.bold())
        }
    }

    private func hourLabel(_ hour: Int) -> String {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
        return date.formatted(.dateTime.hour())
    }

    private func roleName(_ role: Highlights.Role) -> LocalizedStringKey {
        switch role {
        case .nightOwl: "Night owl"
        case .earlyBird: "Early bird"
        case .novelist: "Novelist"
        case .minimalist: "Minimalist"
        case .speedster: "Speedster"
        case .ghost: "Ghost"
        case .starter: "Conversation starter"
        case .emojiPoet: "Emoji poet"
        case .machineGun: "Machine gun"
        case .interrogator: "Interrogator"
        case .comedian: "Comedian"
        case .paparazzi: "Paparazzi"
        }
    }
}
