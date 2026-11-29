import SwiftUI
import UniformTypeIdentifiers

/// No chat yet: how to get one out of WhatsApp, and the button to pick it.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var importing = false
    @State private var showingPaywall = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Analyze your WhatsApp chat")
                        .font(.largeTitle.bold())
                    Text("Statistics, a PDF of the whole chat and your Wrapped story. Everything happens on this iPhone — your chat is never uploaded.")
                        .foregroundStyle(.secondary)
                }

                Button {
                    importing = true
                } label: {
                    Label("Choose exported chat", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("Try it with a sample chat") {
                    Task { await model.importSample() }
                }
                .frame(maxWidth: .infinity)

                ExportGuide()
            }
            .padding()
        }
        .navigationTitle("WhatsAnalyze")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Pro", systemImage: "sparkles") { showingPaywall = true }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.zip, .plainText]) { result in
            if case .success(let url) = result {
                Task { await model.importChat(from: url) }
            }
        }
        .sheet(isPresented: $showingPaywall) {
            NavigationStack { PaywallView() }
        }
    }
}

/// Port of the web's export explainer, iPhone first.
struct ExportGuide: View {
    var body: some View {
        GroupBox("How to export a chat") {
            VStack(alignment: .leading, spacing: 12) {
                step(1, "Open the chat in WhatsApp and tap its name at the top.")
                step(2, "Scroll down and tap **Export Chat**. *Without Media* is faster.")
                step(3, "Pick **WhatsAnalyze** in the share sheet — or save the file and choose it above.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
        }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(.brand))
            Text(text)
        }
    }
}
