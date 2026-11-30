import ChatKit
import PDFKit
import SwiftUI

/// The WhatsApp-to-PDF tool. The choices are native; the PDF is made by the
/// web app's own code (`WebEmbed`), so it is the same document
/// whatsanalyze.com prints. Free: the first 100 messages in the free looks.
/// Pro or a purchase for this chat: everything.
struct PDFToolView: View {
    let loaded: ChatLibrary.LoadedChat

    @Environment(Store.self) private var store
    /// The web's starting options for this chat: names on in groups, the
    /// region's usual paper.
    @State private var options: ChatPDFOptions
    @State private var pdfURL: URL?
    @State private var progress: Int?
    @State private var showingPaywall = false
    @State private var errorMessage: String?

    init(loaded: ChatLibrary.LoadedChat) {
        self.loaded = loaded
        _options = State(initialValue: ChatPDFOptions(
            participantCount: loaded.saved.participants.count,
            regionCode: Locale.current.region?.identifier
        ))
    }

    private var fingerprint: String? { loaded.saved.fingerprint }
    private var fullAccess: Bool { store.access.allows(.fullPDF(chatFingerprint: fingerprint)) }
    private var proLocked: Bool { options.isPremiumDesign && !fullAccess }

    var body: some View {
        Form {
            Section("Look") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(ChatPDFStyle.all) { style in
                            StyleSwatch(style: style, selected: options.style == style.id)
                                .onTapGesture { options.choose(style.id) }
                        }
                    }
                    .padding(.vertical, 4)
                }
                Picker("Text size", selection: $options.textSize) {
                    Text("Small").tag(ChatPDFOptions.TextSize.s)
                    Text("Medium").tag(ChatPDFOptions.TextSize.m)
                    Text("Large").tag(ChatPDFOptions.TextSize.l)
                }
                .pickerStyle(.segmented)
                Picker("Paper", selection: $options.paper) {
                    Text("A4").tag(ChatPDFOptions.Paper.a4)
                    Text("Letter").tag(ChatPDFOptions.Paper.letter)
                    Text("A5").tag(ChatPDFOptions.Paper.a5)
                }
            }

            Section {
                Picker(selection: $options.font) {
                    Text("Default").tag(ChatPDFOptions.Font.default)
                    Text("Serif").tag(ChatPDFOptions.Font.serif)
                    Text("Rounded").tag(ChatPDFOptions.Font.rounded)
                    Text("Typewriter").tag(ChatPDFOptions.Font.typewriter)
                } label: {
                    ProLabel("Font")
                }
                Toggle(isOn: $options.book) { ProLabel("Book layout, a chapter per month") }
                TextField("Cover title (default: the chat's name)", text: $options.coverTitle)
                TextField("Dedication, e.g. For our 5th anniversary", text: $options.dedication, axis: .vertical)
            } header: {
                Text("Design")
            } footer: {
                if proLocked {
                    Text("Pro choices show in your PDF with Pro or after unlocking this chat. The free PDF uses the free looks.")
                }
            }

            Section("Content") {
                Picker("My messages (right side)", selection: $options.me) {
                    Text("Automatic").tag(String?.none)
                    ForEach(loaded.saved.participants, id: \.self) { name in
                        Text(name).tag(String?.some(name))
                    }
                }
                Toggle("Times", isOn: $options.showTimes)
                Toggle("Names on every message", isOn: $options.showNames)
                Toggle("Hide WhatsApp notices", isOn: $options.hideSystem)
                Toggle("Analysis pages after the cover", isOn: $options.analysis)
            }

            Section {
                Button {
                    Task { await render() }
                } label: {
                    if let progress {
                        HStack {
                            ProgressView(value: Double(progress), total: 100)
                            Text("\(progress)%").monospacedDigit().foregroundStyle(.secondary)
                        }
                    } else {
                        Label(fullAccess ? "Create PDF" : "Create free PDF (first \(ChatPDFOptions.sampleCount) messages)", systemImage: "doc.badge.plus")
                            .frame(maxWidth: .infinity)
                    }
                }
                .disabled(progress != nil)

                if !fullAccess {
                    Button("Unlock the whole chat", systemImage: "lock.open") { showingPaywall = true }
                }
            } footer: {
                Text("\(loaded.saved.messageCount) messages. The PDF is made on this iPhone; the chat never leaves it.")
            }
        }
        .navigationTitle("Chat to PDF")
        .navigationDestination(item: $pdfURL) { url in
            PDFPreview(url: url)
        }
        .sheet(isPresented: $showingPaywall) {
            NavigationStack {
                PaywallView(chatFingerprint: fingerprint, reason: "Get the whole chat as a PDF, in every design")
            }
        }
        .alert("Couldn't create the PDF", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func render() async {
        progress = 0
        defer {
            progress = nil
            WebEmbed.shared.onProgress = nil
        }
        WebEmbed.shared.onProgress = { progress = $0 }
        do {
            // The chat's own name: a cover title is a Pro choice, carried in
            // the options, which the web code drops without full access.
            pdfURL = try await WebEmbed.shared.renderPDF(
                text: loaded.text,
                title: loaded.saved.title,
                options: options.webOptions,
                fullAccess: fullAccess
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// A label with the PRO chip, as the web marks Pro choices.
private struct ProLabel: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
            ProChip()
        }
    }
}

private struct ProChip: View {
    var body: some View {
        Text("PRO")
            .font(.caption2.bold())
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Theme.accent, in: .capsule)
            .foregroundStyle(.white)
    }
}

private struct StyleSwatch: View {
    let style: ChatPDFStyle
    let selected: Bool

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(hex: style.page))
                    .frame(width: 72, height: 96)
                    .overlay {
                        VStack(spacing: 6) {
                            Capsule().fill(Color(hex: style.bubbleIn)).frame(width: 40, height: 12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Capsule().fill(Color(hex: style.bubbleOut)).frame(width: 40, height: 12)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                            Capsule().fill(Color(hex: style.bubbleIn)).frame(width: 30, height: 12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(8)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(selected ? Theme.accent : Color.secondary.opacity(0.3), lineWidth: selected ? 3 : 1)
                    }
                if style.isPro {
                    ProChip().offset(x: 6, y: -6)
                }
            }
            Text(style.id.rawValue.replacingOccurrences(of: "-", with: " ").capitalized)
                .font(.caption)
        }
    }
}

/// A made PDF, with the share button.
struct PDFPreview: View {
    let url: URL

    var body: some View {
        PDFKitView(url: url)
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(url.deletingPathExtension().lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ShareLink(item: url)
            }
    }
}

private struct PDFKitView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url { view.document = PDFDocument(url: url) }
    }
}
