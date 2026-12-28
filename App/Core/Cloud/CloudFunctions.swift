import Foundation

/// The website's Cloud Functions (SpiritFour/whatsanalyze, `functions/`),
/// called over HTTPS the way Firebase's callable SDK calls them:
/// `POST <base>/<name>` with `{"data": …}`, answered with `{"result": …}` or
/// `{"error": {"message": …}}`. No Firebase SDK, no account.
///
/// What the app calls: the cloud AI (`analyzeChatAi`, `coachChatAi`,
/// `getAiAllowance`) and the web → app unlock (`requestAppUnlockCode`,
/// `verifyAppUnlockCode`, `refreshAppEntitlement`). See the web repo's
/// `docs/ios-app-pro.md`.
///
/// On the main actor: requests and answers are JSON objects as the web code
/// and JSONSerialization have them (not Sendable); only the network wait
/// leaves it.
@MainActor
enum CloudFunctions {
    /// A call that didn't give a result: the function's own code
    /// ("not_subscribed", "daily_limit", "invalid_code", …), "offline", or
    /// "analysis_failed" for anything else.
    nonisolated struct Failure: Error, Equatable {
        let code: String
    }

    /// Release builds use the live site's project; Debug builds the dev
    /// project (Stripe test mode, and it accepts the StoreKit configuration
    /// file's purchases). `-CloudFunctionsBaseURL <url>` as a launch argument
    /// overrides both, e.g. the Firebase emulator:
    /// `http://127.0.0.1:5001/whatsanalyze-wrapped/us-central1`.
    static var baseURL: URL {
        if let override = UserDefaults.standard.string(forKey: "CloudFunctionsBaseURL"),
           let url = URL(string: override) {
            return url
        }
        #if DEBUG
        return URL(string: "https://us-central1-whatsanalyze-wrapped.cloudfunctions.net")!
        #else
        return URL(string: "https://us-central1-whatsanalyze-80665.cloudfunctions.net")!
        #endif
    }

    /// Stores what a share link opens, as the website does: one document only
    /// the link's holder can decrypt, since its key is in the link alone.
    /// The database lets anyone create one and nobody list or change them.
    static func storeShare(id: String, encrypted: String) async throws {
        #if DEBUG
        let project = "whatsanalyze-wrapped"
        #else
        let project = "whatsanalyze-80665"
        #endif
        var url = URL(string: "https://firestore.googleapis.com/v1/projects/\(project)/databases/(default)/documents/data")!
        url.append(queryItems: [URLQueryItem(name: "documentId", value: id)])
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["fields": ["data": ["stringValue": encrypted]]])
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { throw Failure(code: "offline") }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure(code: "share_failed") }
    }

    private static let offline: Set<URLError.Code> = [
        .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
        .cannotFindHost, .cannotConnectToHost, .internationalRoamingOff,
    ]

    /// Calls one function; its `result`, as JSONSerialization reads it.
    static func call(_ name: String, _ data: [String: Any], timeout: TimeInterval = 120) async throws -> Any {
        var request = URLRequest(url: baseURL.appending(path: name))
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["data": data])

        let body: Data
        let response: URLResponse
        do {
            (body, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError {
            throw Failure(code: offline.contains(error.code) ? "offline" : "analysis_failed")
        }
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        if let error = json?["error"] as? [String: Any] {
            throw Failure(code: error["message"] as? String ?? "analysis_failed")
        }
        guard (response as? HTTPURLResponse)?.statusCode == 200, let json, let result = json["result"] else {
            throw Failure(code: "analysis_failed")
        }
        return result
    }
}
