import Foundation
import UIKit
import WebKit

/// Runs the web app's own code (built from WebEmbed/ into the app's
/// `WebEmbed` resources folder) in a hidden web view, so the app's PDFs are
/// exactly whatsanalyze.com's. Everything stays on the device: pages come
/// from the app bundle through a private URL scheme, and the network is never
/// used.
///
/// The hidden page is made on first use and kept. When it fails — it never
/// says it is ready, its process is ended by the system (memory, a very large
/// chat), or a render throws — it is thrown away and the next PDF starts on a
/// fresh page, so one failure never breaks every later PDF.
@MainActor
final class WebEmbed: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    static let shared = WebEmbed()
    nonisolated static let scheme = "wa-embed"

    enum Failure: LocalizedError {
        case missingBundle
        case notReady
        case badResult

        var errorDescription: String? {
            switch self {
            case .missingBundle: String(localized: "The PDF engine is missing from this build.")
            case .notReady: String(localized: "The PDF engine didn't start. Please try again.")
            case .badResult: String(localized: "The PDF could not be created.")
            }
        }
    }

    /// 0–100 while a PDF's pages are made.
    var onProgress: ((Int) -> Void)?
    /// The step a PDF is on: "charts" (the analysis cards), then "pages".
    var onPhase: ((String) -> Void)?

    private var webView: WKWebView?
    private var isReady = false
    private var waitingForReady: [CheckedContinuation<Bool, Never>] = []
    private var readyTimeout: Task<Void, Never>?

    /// The web code's language: the app's, when the site has it (else English).
    static var locale: String {
        Locale.current.language.languageCode?.identifier ?? "en"
    }

    static var bundleRoot: URL? {
        Bundle.main.url(forResource: "WebEmbed", withExtension: nil)
    }

    static func url(_ page: String) -> URL {
        URL(string: "\(scheme)://app/\(page)")!
    }

    // MARK: PDF

    /// The chat as a PDF, made by the web's `renderChatViewPdf`.
    /// `media` is `LoadedChat.webMedia`: the photos, video posters and voice
    /// messages kept with the chat, which the pages show; `images` the
    /// design's own pictures (`PDFImages.web`).
    func renderPDF(text: String, title: String, options: [String: Any], images: [String: Any], media: [String: Any], transcripts: [String: String], fullAccess: Bool) async throws -> URL {
        try await render(
            "return await window.WhatsAnalyzePDF.render(request)",
            request: [
                "text": text,
                "title": title,
                "locale": Self.locale,
                "options": options,
                "images": images,
                "media": media,
                "transcripts": transcripts,
                "fullAccess": fullAccess,
            ],
            fileName: Self.fileName(for: title)
        )
    }

    /// The court transcript (the site's court-evidence and
    /// proof-of-relationship PDF), made by the web's `renderCourtPdf`.
    func renderCourtPDF(text: String, title: String, letter: Bool, fullAccess: Bool) async throws -> URL {
        try await render(
            "return await window.WhatsAnalyzePDF.renderCourt(request)",
            request: ["text": text, "paper": letter ? "letter" : "a4", "fullAccess": fullAccess],
            fileName: Self.fileName(for: title, prefix: "WhatsApp Court Transcript")
        )
    }

    // MARK: Other messengers

    /// One chat of an export that holds several.
    struct OfferedChat: Identifiable, Hashable, Sendable {
        let id: String
        let title: String
        let messages: Int
    }

    enum Imported {
        /// The chat, written as a WhatsApp export.
        case chat(text: String, title: String?)
        case several([OfferedChat])
    }

    /// Files handed to the page, at `/import/`.
    nonisolated static let importFolder = FileManager.default.temporaryDirectory.appendingPathComponent("import", isDirectory: true)

    /// Reads another messenger's export (Telegram, Signal, Instagram,
    /// Messenger, LINE, KakaoTalk) with the website's importer. `name` is a
    /// file in `importFolder`.
    func importChat(_ name: String, pick: String? = nil) async throws -> Imported {
        let webView = try await page("pdf.html")
        var url = Self.url("import")
        url.append(path: name)
        let request: [String: Any] = ["url": url.absoluteString, "name": name, "pick": pick.map { $0 as Any } ?? NSNull()]
        let result = try await webView.callAsyncJavaScript(
            "return await window.WhatsAnalyzePDF.importChat(request)", arguments: ["request": request], contentWorld: .page
        ) as? [String: Any]
        if let text = result?["text"] as? String { return .chat(text: text, title: result?["title"] as? String) }
        guard let chats = result?["chats"] as? [[String: Any]] else { throw Failure.badResult }
        return .several(chats.compactMap { chat in
            guard let id = chat["id"] as? String else { return nil }
            return OfferedChat(id: id, title: chat["title"] as? String ?? id, messages: (chat["messages"] as? NSNumber)?.intValue ?? 0)
        })
    }

    /// Runs one of the page's render functions; the PDF comes back as base64.
    private func render(_ script: String, request: [String: Any], fileName: String) async throws -> URL {
        let webView = try await page("pdf.html")
        let result: Any?
        do {
            result = try await webView.callAsyncJavaScript(script, arguments: ["request": request], contentWorld: .page)
        } catch {
            if self.webView === webView { tearDown() }
            throw error
        }
        guard let base64 = result as? String, let data = Data(base64Encoded: base64) else { throw Failure.badResult }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(fileName)
            .appendingPathExtension("pdf")
        try data.write(to: url, options: .atomic)
        return url
    }

    static func fileName(for title: String, prefix: String = "WhatsApp Chat") -> String {
        let cleaned = title.components(separatedBy: CharacterSet(charactersIn: "/\\?%*|\"<>:")).joined()
        return cleaned.isEmpty ? prefix : "\(prefix) - \(cleaned)"
    }

    // MARK: Hidden page

    private func page(_ name: String) async throws -> WKWebView {
        guard let root = Self.bundleRoot else { throw Failure.missingBundle }
        if let webView, isReady { return webView }
        if webView == nil {
            let configuration = Self.configuration(root: root, handler: self, messages: ["ready", "progress", "phase"])
            let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 1200), configuration: configuration)
            webView.navigationDelegate = self
            // In a window, but out of sight: a web view outside any window
            // can be suspended by the system while it works.
            webView.isUserInteractionEnabled = false
            webView.alpha = 0.01
            webView.frame.origin = CGPoint(x: -10_000, y: 0)
            Self.keyWindow?.addSubview(webView)
            webView.load(URLRequest(url: Self.url(name)))
            self.webView = webView
            readyTimeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled else { return }
                self?.failWaiting()
            }
        }
        let ready = await withCheckedContinuation { waitingForReady.append($0) }
        guard ready, let webView else { throw Failure.notReady }
        return webView
    }

    /// Lets everyone waiting for the page go with an error, and drops it.
    private func failWaiting() {
        let waiting = waitingForReady
        waitingForReady.removeAll()
        tearDown()
        waiting.forEach { $0.resume(returning: false) }
    }

    private func tearDown() {
        readyTimeout?.cancel()
        readyTimeout = nil
        webView?.configuration.userContentController.removeAllScriptMessageHandlers()
        webView?.navigationDelegate = nil
        webView?.removeFromSuperview()
        webView = nil
        isReady = false
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        switch message.name {
        case "ready":
            isReady = true
            readyTimeout?.cancel()
            readyTimeout = nil
            let waiting = waitingForReady
            waitingForReady.removeAll()
            waiting.forEach { $0.resume(returning: true) }
        case "progress":
            if let percent = message.body as? Int { onProgress?(percent) }
        case "phase":
            if let phase = message.body as? String { onPhase?(phase) }
        default:
            break
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard webView === self.webView else { return }
        failWaiting()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        guard webView === self.webView else { return }
        failWaiting()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        guard webView === self.webView else { return }
        failWaiting()
    }

    // MARK: Shared setup

    /// A web view setup that serves the bundled pages and nothing else.
    static func configuration(root: URL, handler: WKScriptMessageHandler, messages: [String]) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(
            BundleSchemeHandler(root: root, mediaRoot: AppGroup.library.mediaRoot),
            forURLScheme: scheme
        )
        for name in messages {
            configuration.userContentController.add(handler, name: name)
        }
        // The site's own analytics events (Telemetry).
        configuration.userContentController.add(Telemetry.WebBridge.shared, name: Telemetry.WebBridge.name)
        configuration.websiteDataStore = .nonPersistent()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        return configuration
    }

    private static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
    }
}

/// Serves the files of the bundled `WebEmbed` folder to the web view, and
/// under `/media/<chat id>/` the media kept with a saved chat.
@MainActor
final class BundleSchemeHandler: NSObject, WKURLSchemeHandler {
    let root: URL
    let mediaRoot: URL?

    init(root: URL, mediaRoot: URL? = nil) {
        self.root = root
        self.mediaRoot = mediaRoot
    }

    private static let types = [
        "html": "text/html", "js": "text/javascript", "mjs": "text/javascript", "css": "text/css",
        "json": "application/json", "ttf": "font/ttf", "woff2": "font/woff2", "png": "image/png",
        "jpg": "image/jpeg", "jpeg": "image/jpeg", "svg": "image/svg+xml", "mp3": "audio/mpeg",
        "opus": "audio/ogg", "ogg": "audio/ogg", "m4a": "audio/mp4",
    ]

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        let path = url.path
        let (folder, file): (URL, URL) = if let mediaRoot, path.hasPrefix("/media/") {
            (mediaRoot, mediaRoot.appendingPathComponent(String(path.dropFirst("/media/".count))))
        } else if path.hasPrefix("/import/") {
            (WebEmbed.importFolder, WebEmbed.importFolder.appendingPathComponent(String(path.dropFirst("/import/".count))))
        } else {
            (root, root.appendingPathComponent(path))
        }
        // Nothing outside the folder, whatever the path says.
        guard file.standardizedFileURL.path.hasPrefix(folder.standardizedFileURL.path + "/"),
              let data = try? Data(contentsOf: file, options: .mappedIfSafe) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": Self.types[file.pathExtension.lowercased()] ?? "application/octet-stream",
                "Content-Length": String(data.count),
            ]
        )!
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}
