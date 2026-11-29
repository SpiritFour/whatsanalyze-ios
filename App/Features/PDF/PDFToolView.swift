import ChatKit
import PDFKit
import SwiftUI

/// The WhatsApp-to-PDF tool (`components/tools/ChatPdfTool.vue`): pick a look,
/// whose messages go on the right, and make the PDF. Free: the first 100
/// messages in the free looks. Pro or a purchase for this chat: everything.
struct PDFToolView: View {
    let chat: Chat
    let analysis: ChatAnalysis

    @Environment(Store.self) private var store
    @State private var options = ChatPDFOptions()
    @State private var pdfURL: URL?
    @State private var isRendering = false
    @State private var showingPaywall = false
    @State private var errorMessage: String?

    private var fingerprint: String? { chat.fingerprint }
    private var fullAccess: Bool { store.access.allows(.fullPDF(chatFingerprint: fingerprint)) }

    var body: some View {
        Form {
            Section("Design") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(ChatPDFStyle.all) { style in
                            StyleSwatch(style: style, selected: options.style == style.id)
                                .onTapGesture { options.style = style.id }
                        }
                    }
                    .padding(.vertical, 4)
                }
                if options.isPremiumDesign && !fullAccess {
                    Label("Pro design — the free PDF uses iPhone light", systemImage: "sparkles")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Layout") {
                Picker("My messages", selection: $options.me) {
                    Text("Automatic").tag(String?.none)
                    ForEach(chat.participants, id: \.self) { name in
                        Text(name).tag(String?.some(name))
                    }
                }
                Toggle("Show times", isOn: $options.showTimes)
                Toggle("Hide WhatsApp notices", isOn: $options.hideSystem)
                Picker("Paper", selection: $options.paper) {
                    Text("A4").tag(ChatPDFOptions.Paper.a4)
                    Text("Letter").tag(ChatPDFOptions.Paper.letter)
                    Text("A5").tag(ChatPDFOptions.Paper.a5)
                }
                VStack(alignment: .leading) {
                    Text("Text size \(Int(options.textSize)) pt")
                    Slider(value: $options.textSize, in: 8...16, step: 1)
                }
            }

            Section {
                Button {
                    Task { await render() }
                } label: {
                    if isRendering {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Label(fullAccess ? "Create PDF" : "Create free PDF (first \(ChatPDFOptions.sampleCount) messages)", systemImage: "doc.badge.plus")
                            .frame(maxWidth: .infinity)
                    }
                }
                .disabled(isRendering)

                if !fullAccess {
                    Button("Unlock the full PDF", systemImage: "lock.open") { showingPaywall = true }
                }
            } footer: {
                Text("\(analysis.totalMessages) messages. The PDF is made on this iPhone; the chat never leaves it.")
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
        .alert("Couldn't create the PDF", isPresented: .constant(errorMessage != nil)) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func render() async {
        isRendering = true
        defer { isRendering = false }
        // Let the spinner draw before the main actor is busy drawing pages.
        await Task.yield()
        do {
            pdfURL = try ChatPDFRenderer(chat: chat, options: options, fullAccess: fullAccess).render()
        } catch {
            errorMessage = error.localizedDescription
        }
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
                            .strokeBorder(selected ? Color.brand : Color.secondary.opacity(0.3), lineWidth: selected ? 3 : 1)
                    }
                if style.isPro {
                    Text("PRO")
                        .font(.caption2.bold())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.brand, in: .capsule)
                        .foregroundStyle(.white)
                        .offset(x: 6, y: -6)
                }
            }
            Text(style.id.rawValue.replacingOccurrences(of: "-", with: " ").capitalized)
                .font(.caption)
        }
    }
}

private struct PDFPreview: View {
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
