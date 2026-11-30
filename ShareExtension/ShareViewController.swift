import ChatKit
import Observation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// "WhatsAnalyze" in WhatsApp's Export Chat share sheet. Drops the export in
/// the App Group inbox (with its media, a copy-on-write clone; nothing is
/// decoded here, an extension has little memory), and the app picks it up the
/// next time it comes to the foreground, making small previews of the media.
final class ShareViewController: UIViewController {
    private let model = ShareModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShareView(model: model) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        })
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)

        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? [])
            .flatMap { $0.attachments ?? [] }
        model.receive(providers)
    }
}

@MainActor
@Observable
final class ShareModel {
    enum State {
        case working
        case saved(title: String)
        case failed(String)
    }

    private(set) var state: State = .working

    /// What WhatsApp sends: a .zip on iPhone, a .txt from some versions.
    private static let types: [UTType] = [.zip, UTType("com.pkware.zip-archive") ?? .zip, .plainText]

    func receive(_ providers: [NSItemProvider]) {
        guard let (provider, type) = Self.pick(providers) else {
            state = .failed(String(localized: "This isn't a WhatsApp chat export. In WhatsApp, open the chat, tap its name and choose Export Chat."))
            return
        }
        let inbox = AppGroup.inbox
        // The file only exists until the handler returns, so it is read right
        // there, off the main thread.
        _ = provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { @Sendable url, error in
            let result: Result<String, Error>
            if let url {
                result = Result { try inbox.deposit(fileAt: url) }
            } else {
                result = .failure(error ?? ChatArchive.Failure.unsupportedFile)
            }
            Task { @MainActor in self.finish(result) }
        }
    }

    private func finish(_ result: Result<String, Error>) {
        switch result {
        case .success(let title):
            state = .saved(title: title)
        case .failure:
            state = .failed(String(localized: "WhatsAnalyze couldn't read this file. Export the chat again with \"Without Media\" and try once more."))
        }
    }

    private static func pick(_ providers: [NSItemProvider]) -> (NSItemProvider, UTType)? {
        for type in types {
            if let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(type.identifier) }) {
                return (provider, type)
            }
        }
        return nil
    }
}

private struct ShareView: View {
    let model: ShareModel
    let done: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Spacer()
                switch model.state {
                case .working:
                    ProgressView()
                        .controlSize(.large)
                    Text("Adding chat…").font(.headline)
                case .saved(let title):
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(Color(red: 0x21 / 255, green: 0xA6 / 255, blue: 0x8D / 255))
                        .symbolEffect(.bounce, value: title)
                    Text("“\(title)” is saved")
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                    Text("Open WhatsAnalyze to see its analysis, make a PDF or play your Wrapped.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                case .failed(let message):
                    Image(systemName: "exclamationmark.bubble.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(.orange)
                    Text(message)
                        .multilineTextAlignment(.center)
                }
                Spacer()
            }
            .padding(32)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: done)
                }
            }
            .navigationTitle("WhatsAnalyze")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
