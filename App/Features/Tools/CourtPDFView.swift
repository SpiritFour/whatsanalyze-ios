import ChatKit
import SwiftUI

/// The court transcript: the website's court-evidence and
/// proof-of-relationship PDF (`renderCourtPdf`), made on the device. Free: a
/// preview copy of the first 100 messages. Pro or this chat unlocked (the
/// same one-time purchase as the chat PDF): the whole transcript.
struct CourtPDFView: View {
    let loaded: ChatLibrary.LoadedChat

    @Environment(Store.self) private var store
    /// US courts and lawyers file on Letter; the rest of the world on A4.
    @State private var letter = ChatPDFOptions.defaultPaper(regionCode: Locale.current.region?.identifier) == .letter
    @State private var pdfURL: URL?
    @State private var progress: Int?
    @State private var showingPaywall = false
    @State private var errorMessage: String?

    private var fingerprint: String? { loaded.saved.fingerprint }
    private var fullAccess: Bool { store.access.allows(.fullPDF(chatFingerprint: fingerprint)) }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("A verbatim transcript for a court, a lawyer or an authority — or as proof of a relationship.")
                    Text("Every message with its exact time, a list of who wrote how much, and a SHA-256 fingerprint of the export's chat file, so anyone can check nothing was changed.")
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .padding(.vertical, 4)
            }

            Section("Paper") {
                Picker("Paper", selection: $letter) {
                    Text("A4").tag(false)
                    Text("US Letter").tag(true)
                }
                .pickerStyle(.segmented)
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
                        Label(fullAccess ? "Create transcript" : "Create preview (first \(ChatPDFOptions.sampleCount) messages)", systemImage: "doc.badge.plus")
                            .frame(maxWidth: .infinity)
                    }
                }
                .disabled(progress != nil)

                if !fullAccess {
                    Button("Unlock the whole transcript", systemImage: "lock.open") { showingPaywall = true }
                }
            } footer: {
                Text("The preview is marked as not for submission. The app keeps only the chat's text, so photos and other media are listed but not included or fingerprinted.")
            }
        }
        .navigationTitle("Court transcript")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $pdfURL) { url in
            PDFPreview(url: url)
        }
        .sheet(isPresented: $showingPaywall) {
            NavigationStack {
                PaywallView(chatFingerprint: fingerprint, reason: "Get the whole court transcript and chat PDF of this chat")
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
            pdfURL = try await WebEmbed.shared.renderCourtPDF(
                text: loaded.text,
                title: loaded.saved.title,
                letter: letter,
                fullAccess: fullAccess
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
