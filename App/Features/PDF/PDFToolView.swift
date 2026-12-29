import ChatKit
import PDFKit
import StoreKit
import SwiftUI

/// The chat's PDFs, both made by the web app's own code (`WebEmbed`), so
/// they are the documents whatsanalyze.com prints:
/// - the chat book (the WhatsApp-to-PDF tool), with the website's live
///   preview of the chosen look;
/// - the court transcript (court evidence, proof of a relationship).
///
/// Free: the first 100 messages, in the free looks. Pro or this chat
/// unlocked (one purchase for both documents): everything.
struct PDFToolView: View {
    enum Document: Hashable {
        case chatBook, court
    }

    let loaded: ChatLibrary.LoadedChat

    @Environment(Store.self) private var store
    @Environment(ChatLibrary.self) private var library
    @Environment(\.purchase) private var purchase
    @State private var document: Document
    /// The web's starting options for this chat: names on in groups, the
    /// region's usual paper.
    @State private var options: ChatPDFOptions
    /// The design's pictures, for this PDF only: not kept.
    @State private var images = PDFImages()
    @State private var previewsCover = false
    /// US courts and lawyers file on Letter; the rest of the world on A4.
    @State private var courtLetter: Bool
    @State private var pdfURL: URL?
    @State private var job: Job?
    @State private var showingPaywall = false
    @State private var buying = false
    @State private var errorMessage: String?

    /// A PDF being made: its step, and the pages' percentage.
    struct Job: Equatable {
        var phase = "start"
        var percent = 0
    }

    init(loaded: ChatLibrary.LoadedChat, document: Document = .chatBook) {
        self.loaded = loaded
        _document = State(initialValue: document)
        let options = ChatPDFOptions(
            participantCount: loaded.saved.participants.count,
            regionCode: Locale.current.region?.identifier
        )
        _options = State(initialValue: options)
        _courtLetter = State(initialValue: options.paper == .letter)
    }

    private var pageColor: String {
        options.style == .custom ? options.colors.page : ChatPDFStyle.style(options.style).page
    }

    /// Who the reader said they are, unless they picked someone here.
    private func pickMe() {
        guard options.me == nil, let me = ChatMemory(json: library.memory(loaded.saved.id)).me,
              loaded.saved.participants.contains(me) else { return }
        options.me = me
    }

    private var fingerprint: String? { loaded.saved.fingerprint }
    private var fullAccess: Bool { store.access.allows(.fullPDF(chatFingerprint: fingerprint)) }
    private var proLocked: Bool { options.isPremiumDesign && !fullAccess }

    var body: some View {
        Form {
            Section {
                Picker("Document", selection: $document) {
                    Text("Chat book").tag(Document.chatBook)
                    Text("Court transcript").tag(Document.court)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            switch document {
            case .chatBook: chatBookSections
            case .court: courtSections
            }
        }
        .safeAreaInset(edge: .bottom) { actionBar }
        .onAppear(perform: pickMe)
        .navigationTitle("PDF")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $pdfURL) { url in
            PDFPreview(url: url)
        }
        .sheet(isPresented: $showingPaywall) {
            NavigationStack {
                PaywallView(chatFingerprint: fingerprint, reason: "Every PDF of every chat, in every design", source: "pdf")
            }
            .preferredColorScheme(.light)
        }
        // Bought or restored from the paywall: nothing left to offer.
        .onChange(of: fullAccess) { _, full in
            if full { showingPaywall = false }
        }
        .alert("Couldn't create the PDF", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .screen("pdf")
    }

    // MARK: Chat book

    @ViewBuilder private var chatBookSections: some View {
        Section {
            EmbedWebView(
                page: "preview.html",
                object: "WhatsAnalyzePreview",
                request: ["text": loaded.text, "title": loaded.saved.title, "locale": WebEmbed.locale, "media": loaded.webMedia],
                background: .clear,
                update: (
                    key: AnyHashable([AnyHashable(options), AnyHashable(images), AnyHashable(fullAccess), AnyHashable(previewsCover)]),
                    request: [
                        "options": options.webOptions,
                        "images": images.web,
                        "fullAccess": fullAccess,
                        "view": previewsCover ? "cover" : "chat",
                    ]
                )
            )
            .frame(height: previewsCover ? 420 : 300)
            .clipShape(.rect(cornerRadius: Theme.radiusMedium))
            .listRowInsets(EdgeInsets())
            Picker(selection: $previewsCover) {
                Text("Pages", tableName: "PDFDesign").tag(false)
                Text("Cover", tableName: "PDFDesign").tag(true)
            } label: {
                Text("Preview")
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Preview")
        } footer: {
            if proLocked {
                Text("The preview shows your whole design. Pro choices print with Pro or once this chat is unlocked; the free PDF uses a free look.")
            }
        }

        Section("Look") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(ChatPDFStyle.all + [.custom]) { style in
                        Button {
                            options.choose(style.id)
                        } label: {
                            StyleSwatch(style: style, selected: options.style == style.id, marksPro: !fullAccess)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(style.localizedName)
                        .accessibilityAddTraits(options.style == style.id ? .isSelected : [])
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 2)
            }
            if options.style == .custom {
                PDFColorPicker("Background", hex: $options.colors.page)
                PDFColorPicker("Their messages", hex: $options.colors.bubbleIn)
                PDFColorPicker("Your messages", hex: $options.colors.bubbleOut)
                PDFColorPicker("Accent", hex: $options.colors.accent)
            }
            Picker("Text size", selection: $options.textSize) {
                Text("Small").tag(ChatPDFOptions.TextSize.s)
                Text("Medium").tag(ChatPDFOptions.TextSize.m)
                Text("Large").tag(ChatPDFOptions.TextSize.l)
            }
            Picker("Paper", selection: $options.paper) {
                Text("A4").tag(ChatPDFOptions.Paper.a4)
                Text("US Letter").tag(ChatPDFOptions.Paper.letter)
                Text("A5").tag(ChatPDFOptions.Paper.a5)
            }
        }

        Section {
            Picker(selection: $options.font) {
                Text("Standard").tag(ChatPDFOptions.Font.default)
                Text("Book").tag(ChatPDFOptions.Font.serif)
                Text("Rounded").tag(ChatPDFOptions.Font.rounded)
                Text("Typewriter").tag(ChatPDFOptions.Font.typewriter)
            } label: {
                ProLabel("Font", marksPro: !fullAccess)
            }
            Toggle(isOn: $options.book) { ProLabel("Book layout, a chapter per month", marksPro: !fullAccess) }
            if options.book {
                Toggle(isOn: $options.bookCompact) { Text("Compact", tableName: "PDFDesign") }
            }
            Picker(selection: $options.background) {
                ForEach(ChatPDFOptions.Background.allCases, id: \.self) { Text($0.name).tag($0) }
            } label: {
                Text("Background", tableName: "PDFDesign")
            }
            if options.background == .photo {
                PDFPhotoPicker("Choose a photo", image: $images.background)
                LabeledContent {
                    Slider(value: $options.backgroundDim, in: 0...0.9)
                } label: {
                    Text("Fade the photo", tableName: "PDFDesign")
                }
            }
        } header: {
            Text(fullAccess ? LocalizedStringKey("Design") : LocalizedStringKey("Pro design"))
        }

        Section {
            TextField("Cover title (default: the chat's name)", text: $options.coverTitle)
            TextField("Dedication, e.g. For our 5th anniversary", text: $options.dedication, axis: .vertical)
            PDFPhotoPicker("Cover photo", image: $images.cover)
            PDFColorPicker("Cover colour", hex: Binding(
                get: { options.coverColor ?? pageColor },
                set: { options.coverColor = $0 }
            ))
            if options.coverColor != nil {
                Button { options.coverColor = nil } label: { Text("Use the style's colour", tableName: "PDFDesign") }
            }
            Toggle(isOn: $options.coverFaces) { Text("Profile circles", tableName: "PDFDesign") }
        } header: {
            Text("Cover", tableName: "PDFDesign")
        }
        .onChange(of: images.cover) { _, cover in options.coverPhoto = cover != nil }

        Section {
            DisclosureGroup {
                ForEach(loaded.saved.participants, id: \.self) { name in
                    PDFPhotoPicker(verbatim: name, image: $images.avatars[name])
                }
            } label: {
                Text("Profile pictures", tableName: "PDFDesign")
            }
        } footer: {
            Text("Shown in the circles at the top of the chat instead of initials.", tableName: "PDFDesign")
        }
        .onChange(of: images.avatars) { _, avatars in options.avatars = Set(avatars.keys) }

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
            if loaded.saved.media != nil {
                Toggle(isOn: $options.showMedia) { Text("Show photos", tableName: "PDFDesign") }
            }
            if let first = loaded.saved.firstDate, let last = loaded.saved.lastDate, first < last {
                PDFDayPicker("From", day: $options.from, unset: first, in: first...last)
                PDFDayPicker("To", day: $options.to, unset: last, in: first...last)
            }
            Toggle("Analysis pages after the cover", isOn: $options.analysis)
        }
    }

    // MARK: Court transcript

    @ViewBuilder private var courtSections: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("A verbatim transcript for a court, a lawyer or an authority — or as proof of a relationship.")
                Text("Every message with its exact time, who wrote how much, and a SHA-256 fingerprint of the export's chat file, so anyone can check nothing was changed.")
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .padding(.vertical, 4)
        }

        Section {
            Picker("Paper", selection: $courtLetter) {
                Text("A4").tag(false)
                Text("US Letter").tag(true)
            }
        } footer: {
            if fullAccess {
                Text("The app keeps only the chat's text, so photos and other media are named but not included or fingerprinted.")
            } else {
                Text("The free transcript is a preview of the first \(ChatPDFOptions.sampleCount) messages, marked as not for submission. The app keeps only the chat's text, so photos and other media are named but not included or fingerprinted.")
            }
        }
    }

    // MARK: Making it

    /// Always in sight: make the PDF; unlock the chat when it isn't.
    private var actionBar: some View {
        VStack(spacing: 10) {
            Button {
                Task { await render() }
            } label: {
                Group {
                    if let job {
                        HStack(spacing: 10) {
                            ProgressView().tint(.white)
                            Text(jobText(job)).monospacedDigit()
                        }
                    } else {
                        Text(createTitle)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(AccentPillButtonStyle())
            .disabled(job != nil)

            if !fullAccess {
                HStack(spacing: 16) {
                    if let product = store.chatPDFProduct {
                        Button {
                            Task { await buy(product) }
                        } label: {
                            if buying {
                                ProgressView()
                            } else {
                                Text("Unlock this chat · \(product.displayPrice)")
                            }
                        }
                        .disabled(buying)
                    }
                    Button("Get Pro") { showingPaywall = true }
                }
                .font(.subheadline.weight(.semibold))
                .tint(Theme.accentDark)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.bar)
    }

    private var createTitle: LocalizedStringKey {
        switch (document, fullAccess) {
        case (.chatBook, true): "Create PDF"
        case (.chatBook, false): "Create free PDF · first \(ChatPDFOptions.sampleCount) messages"
        case (.court, true): "Create transcript"
        case (.court, false): "Create preview · first \(ChatPDFOptions.sampleCount) messages"
        }
    }

    private func jobText(_ job: Job) -> String {
        switch job.phase {
        case "charts": String(localized: "Drawing the charts…")
        case "pages": String(localized: "Making the pages… \(job.percent)%")
        default: String(localized: "Preparing…")
        }
    }

    private func render() async {
        job = Job()
        defer {
            job = nil
            WebEmbed.shared.onProgress = nil
            WebEmbed.shared.onPhase = nil
        }
        WebEmbed.shared.onPhase = { job?.phase = $0 }
        WebEmbed.shared.onProgress = { percent in
            job?.phase = "pages"
            job?.percent = percent
        }
        do {
            switch document {
            case .chatBook:
                // The chat's own name: a cover title is a Pro choice, carried
                // in the options, which the web code drops without full access.
                pdfURL = try await WebEmbed.shared.renderPDF(
                    text: loaded.text,
                    title: loaded.saved.title,
                    options: options.webOptions,
                    images: images.web,
                    media: loaded.webMedia,
                    transcripts: ChatMemory(json: library.memory(loaded.saved.id)).transcripts,
                    fullAccess: fullAccess
                )
            case .court:
                pdfURL = try await WebEmbed.shared.renderCourtPDF(
                    text: loaded.text,
                    title: loaded.saved.title,
                    letter: courtLetter,
                    fullAccess: fullAccess
                )
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// The one-time unlock of this chat, bought right here.
    private func buy(_ product: Product) async {
        buying = true
        defer { buying = false }
        store.willPurchaseChat(fingerprint: fingerprint)
        Telemetry.checkoutStarted(product)
        do {
            let result = try await purchase(product, options: Store.purchaseOptions(for: product, chatFingerprint: fingerprint))
            if case .success(let verification) = result {
                await store.handle(verification, purchased: true)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// A label with the PRO chip, as the web marks Pro choices; plain once
/// they are paid for.
private struct ProLabel: View {
    let title: LocalizedStringKey
    let marksPro: Bool

    init(_ title: LocalizedStringKey, marksPro: Bool) {
        self.title = title
        self.marksPro = marksPro
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
            if marksPro { ProChip() }
        }
    }
}

private struct StyleSwatch: View {
    let style: ChatPDFStyle
    let selected: Bool
    /// Pro looks carry the chip until they are paid for.
    let marksPro: Bool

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
                if style.isPro, marksPro {
                    ProChip().offset(x: 6, y: -6)
                }
            }
            Text(style.localizedName)
                .font(.caption)
                .foregroundStyle(selected ? Theme.ink : Theme.inkMuted)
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

extension ChatPDFStyle {
    /// The look's name in the app's language, as the website shows it
    /// (`pdfTool.style.*`), but no "Android": App Review 2.3.10; `displayName` stays the English one.
    var localizedName: String {
        switch id {
        case .iphoneLight: String(localized: "iPhone light")
        case .iphoneDark: String(localized: "iPhone dark")
        case .androidLight: String(localized: "Classic light")
        case .androidDark: String(localized: "Classic dark")
        case .ink: String(localized: "Ink saver")
        case .romance: String(localized: "Romance")
        case .vintage: String(localized: "Vintage")
        case .midnight: String(localized: "Midnight")
        case .pastel: String(localized: "Pastel")
        case .contrast: String(localized: "High contrast")
        case .custom: String(localized: "Custom", table: "PDFDesign")
        }
    }
}
