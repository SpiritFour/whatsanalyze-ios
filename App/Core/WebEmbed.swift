import Foundation
import UIKit
import WebKit

/// Runs the web app's own code (built from WebEmbed/ into the app's
/// `WebEmbed` resources folder) in a hidden web view, so the app's PDFs are
/// exactly whatsanalyze.com's. Everything stays on the device: pages come
/// from the app bundle through a private URL scheme, and the network is never
/// used.
@MainActor
final class WebEmbed: NSObject, WKScriptMessageHandler {
    static let shared = WebEmbed()
    static let scheme = "wa-embed"

    enum Failure: LocalizedError {
        case missingBundle
        case badResult

        var errorDescription: String? {
            switch self {
            case .missingBundle: String(localized: "The PDF engine is missing from this build.")
            case .badResult: String(localized: "The PDF could not be created.")
            }
        }
    }

    /// 0–100 while a PDF is made.
    var onProgress: ((Int) -> Void)?

    private var webView: WKWebView?
    private var isReady = false
    private var waitingForReady: [CheckedContinuation<Void, Never>] = []

    private static var root: URL? {
        Bundle.main.url(forResource: "WebEmbed", withExtension: nil)
    }

    // MARK: PDF

    /// The chat as a PDF, made by the web's `renderChatViewPdf`.
    func renderPDF(text: String, title: String, options: [String: Any], fullAccess: Bool) async throws -> URL {
        let webView = try await page("pdf.html")
        let request: [String: Any] = [
            "text": text,
            "title": title,
            "locale": Locale.current.language.languageCode?.identifier ?? "en",
            "options": options,
            "fullAccess": fullAccess,
        ]
        let result = try await webView.callAsyncJavaScript(
            "return await window.WhatsAnalyzePDF.render(request)",
            arguments: ["request": request],
            contentWorld: .page
        )
        guard let base64 = result as? String, let data = Data(base64Encoded: base64) else { throw Failure.badResult }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(Self.fileName(for: title))
            .appendingPathExtension("pdf")
        try data.write(to: url, options: .atomic)
        return url
    }

    static func fileName(for title: String) -> String {
        let cleaned = title.components(separatedBy: CharacterSet(charactersIn: "/\\?%*|\"<>:")).joined()
        return cleaned.isEmpty ? "WhatsApp Chat" : "WhatsApp Chat - \(cleaned)"
    }

    // MARK: Web view

    private func page(_ name: String) async throws -> WKWebView {
        guard let root = Self.root else { throw Failure.missingBundle }
        if let webView, isReady { return webView }
        if webView == nil {
            let configuration = Self.configuration(root: root, handler: self, messages: ["ready", "progress"])
            let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 1200), configuration: configuration)
            // In a window, but out of sight: a web view outside any window
            // can be suspended by the system while it works.
            webView.isUserInteractionEnabled = false
            webView.alpha = 0.01
            webView.frame.origin = CGPoint(x: -10_000, y: 0)
            Self.keyWindow?.addSubview(webView)
            webView.load(URLRequest(url: URL(string: "\(Self.scheme)://app/\(name)")!))
            self.webView = webView
        }
        await withCheckedContinuation { waitingForReady.append($0) }
        return webView!
    }

    /// A web view setup that serves the bundled pages and nothing else.
    static func configuration(root: URL, handler: WKScriptMessageHandler, messages: [String]) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(BundleSchemeHandler(root: root), forURLScheme: scheme)
        for name in messages {
            configuration.userContentController.add(handler, name: name)
        }
        configuration.websiteDataStore = .nonPersistent()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        return configuration
    }

    static var bundleRoot: URL? { root }

    private static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        switch message.name {
        case "ready":
            isReady = true
            waitingForReady.forEach { $0.resume() }
            waitingForReady.removeAll()
        case "progress":
            if let percent = message.body as? Int { onProgress?(percent) }
        default:
            break
        }
    }
}

/// Serves the files of the bundled `WebEmbed` folder to the web view.
@MainActor
final class BundleSchemeHandler: NSObject, WKURLSchemeHandler {
    let root: URL

    init(root: URL) {
        self.root = root
    }

    private static let types = [
        "html": "text/html", "js": "text/javascript", "mjs": "text/javascript", "css": "text/css",
        "json": "application/json", "ttf": "font/ttf", "woff2": "font/woff2", "png": "image/png",
        "jpg": "image/jpeg", "svg": "image/svg+xml", "mp3": "audio/mpeg",
    ]

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        let file = root.appendingPathComponent(url.path)
        // Nothing outside the folder, whatever the path says.
        guard file.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path),
              let data = try? Data(contentsOf: file) else {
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
