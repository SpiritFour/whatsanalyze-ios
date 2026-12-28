import UIKit
import WebKit

/// The web pages' `navigator.share` (WebEmbed's `bridgeShare`): a picture, a
/// text with a link, or both, in the share sheet. Replies once it is closed,
/// with whether something was shared.
@MainActor
final class ShareBridge: NSObject, WKScriptMessageHandlerWithReply {
    static let shared = ShareBridge()
    static let name = "share"

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        guard let body = message.body as? [String: Any], let webView = message.webView else { return (false, nil) }
        var items: [Any] = []
        if let data = (body["data"] as? String).flatMap({ Data(base64Encoded: $0) }) {
            let name = (body["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "whatsanalyze.png"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-"))
            guard (try? data.write(to: url, options: .atomic)) != nil else { return (nil, "The picture could not be saved") }
            items.append(url)
        }
        if let text = body["text"] as? String, !text.isEmpty { items.append(text) }
        guard !items.isEmpty, let presenter = Self.top(of: webView) else { return (false, nil) }

        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = webView
        sheet.popoverPresentationController?.sourceRect = CGRect(x: webView.bounds.midX, y: webView.bounds.midY, width: 1, height: 1)
        let shared = await withCheckedContinuation { continuation in
            sheet.completionWithItemsHandler = { _, completed, _, _ in continuation.resume(returning: completed) }
            presenter.present(sheet, animated: true)
        }
        return (shared, nil)
    }

    private static func top(of view: UIView) -> UIViewController? {
        var top = view.window?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
