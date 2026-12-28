import ChatKit
import SwiftUI

/// "Voice messages as text" (whatsanalyze.com/tools/voice-message-transcription):
/// what was said, written out on this iPhone, listed here and printed under
/// each voice message in the PDF. Part of Pro, as on the website. What is
/// done is kept with the chat, also when it is stopped.
struct VoiceView: View {
    let loaded: ChatLibrary.LoadedChat

    @Environment(ChatLibrary.self) private var library
    @Environment(Store.self) private var store
    @State private var transcripts: [String: String] = [:]
    @State private var languages: [Locale]?
    @State private var language: Locale?
    @State private var work: Task<Void, Never>?
    @State private var done = 0
    @State private var failed = 0
    @State private var stopped = false
    @State private var showingPaywall = false

    private var voices: [MediaItem] { loaded.media.filter { $0.kind == .voice && $0.file != nil } }
    private var left: [MediaItem] { voices.filter { transcripts[$0.name] == nil } }

    var body: some View {
        List {
            Section {
                Text("This chat has \(voices.count) voice messages.", tableName: "Voice")
                    .font(.headline)
                if let languages, !languages.isEmpty {
                    Picker(selection: $language) {
                        ForEach(languages, id: \.identifier) { locale in
                            Text(verbatim: Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier)
                                .tag(Locale?.some(locale))
                        }
                    } label: {
                        Text("Language", tableName: "Voice")
                    }
                    .disabled(work != nil)
                }
                action
            } footer: {
                Text("Write out what was said under each one in your PDF. Transcribed on this device in English, Spanish, German and many more languages: nothing is uploaded.", tableName: "Voice")
            }

            if !transcripts.isEmpty {
                Section {
                    ForEach(voices.filter { transcripts[$0.name] != nil }, id: \.name) { voice in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: voice.name)
                                .font(.caption.monospaced())
                                .foregroundStyle(Theme.inkFaint)
                            Text(verbatim: transcripts[voice.name].flatMap { $0.isEmpty ? nil : $0 } ?? "–")
                                .textSelection(.enabled)
                        }
                    }
                } header: {
                    Text("\(voices.count - left.count) of \(voices.count) voice messages transcribed: they are in your PDF.", tableName: "Voice")
                        .textCase(nil)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.surfaceLight.ignoresSafeArea())
        .foregroundStyle(Theme.ink)
        .environment(\.colorScheme, .light)
        .navigationTitle(ChatTool.voiceMessages.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.surfaceLight, for: .navigationBar)
        .sheet(isPresented: $showingPaywall) {
            NavigationStack { PaywallView(source: "voice") }
        }
        .task {
            transcripts = ChatMemory(json: library.memory(loaded.saved.id)).transcripts
            language = await VoiceTranscriber.usualLanguage()
            languages = await VoiceTranscriber.languages().sorted { $0.identifier < $1.identifier }
        }
        .onDisappear { work?.cancel() }
        .screen("tool_voice-message-transcription")
    }

    @ViewBuilder private var action: some View {
        if work != nil {
            VStack(alignment: .leading, spacing: 10) {
                ProgressView(value: Double(done), total: Double(max(1, voices.count)))
                Text("Transcribing voice message \(min(done + 1, voices.count)) of \(voices.count)", tableName: "Voice")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
                Button { work?.cancel() } label: { Text("Stop", tableName: "Voice") }
            }
        } else if !store.access.isPro {
            Button { showingPaywall = true } label: { Text("Unlock with Pro", tableName: "Voice") }
                .buttonStyle(AccentPillButtonStyle())
        } else if !left.isEmpty {
            Button { start() } label: { Text("Transcribe \(left.count) voice messages", tableName: "Voice") }
                .buttonStyle(AccentPillButtonStyle())
                .disabled(language == nil)
        }
        if languages?.isEmpty == true || stopped {
            Label { Text("The transcription stopped unexpectedly. Try again, or download the PDF without it.", tableName: "Voice") } icon: {
                Image(systemName: "exclamationmark.triangle")
            }
            .font(.subheadline)
        } else if failed > 0, work == nil {
            Text("\(failed) without a transcript. You can retry or download the PDF with those voice notes as they are.", tableName: "Voice")
                .font(.subheadline)
                .foregroundStyle(Theme.inkMuted)
        }
    }

    private func start() {
        guard let language else { return }
        let folder = AppGroup.library.mediaFolder(loaded.saved.id)
        failed = 0
        stopped = false
        done = voices.count - left.count
        work = Task {
            defer { work = nil }
            do {
                try await VoiceTranscriber.prepare(language)
            } catch {
                stopped = !Task.isCancelled
                return
            }
            for voice in left {
                guard !Task.isCancelled, let file = voice.file else { return }
                do {
                    let text = try await VoiceTranscriber.transcribe(folder.appendingPathComponent(file), locale: language)
                    transcripts[voice.name] = text
                    // Kept one by one: stopping loses nothing.
                    library.updateMemory(loaded.saved.id) { $0.transcripts[voice.name] = text }
                } catch {
                    if Task.isCancelled { return }
                    failed += 1
                }
                done += 1
            }
        }
    }
}
