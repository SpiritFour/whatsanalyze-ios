import XCTest

/// The cloud AI and "Already Pro on the web?", against the website's
/// functions in the Firebase emulator (the web repo's
/// `docs/ios-app-pro.md`): the free preview, unlocking with an email code,
/// the full reading, the coach, Settings and the AI tools. Each step is
/// attached as a screenshot (`scripts/sim.sh test` exports them).
///
/// Needs, on this Mac: the functions emulator on 127.0.0.1:5001 and the
/// Firestore emulator on 127.0.0.1:8085 (project whatsanalyze-wrapped).
/// Skipped when they aren't running, as on CI. The test puts a made-up
/// subscription in the Firestore emulator and reads the code from the email
/// the function queued there.
@MainActor
final class CloudAITests: XCTestCase {
    private var app: XCUIApplication!

    private static let functions = "http://127.0.0.1:5001/whatsanalyze-wrapped/us-central1"
    private static let firestore = "http://127.0.0.1:8085/v1/projects/whatsanalyze-wrapped/databases/(default)/documents"
    private static let email = "ios.uitest@example.com"

    func testCloudReadingAndWebUnlock() async throws {
        continueAfterFailure = false
        guard await Self.emulatorsRunning() else {
            throw XCTSkip("The Firebase emulators aren't running on this Mac.")
        }
        try await Self.seedSubscription()

        app = XCUIApplication()
        app.launchArguments += ["-CloudFunctionsBaseURL", Self.functions, "-SampleIsOwnChat", "YES"]
        app.launch()
        openSampleChat()

        // The AI screen: the cloud card first, the on-device one under it.
        let who = app.buttons["Emma"]
        if who.waitForExistence(timeout: 10) { who.tap() }
        let aiCard = app.buttons["AI analysis"]
        XCTAssertTrue(aiCard.waitForExistence(timeout: 30))
        waitUntil(aiCard.isEnabled, timeout: 60, "the chat to load")
        aiCard.tap()
        let preview = app.webViews.buttons["Get my free AI preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 30), "no cloud card")
        sleep(1)
        snapshot("ai-1-choose")
        app.webViews.firstMatch.swipeUp()
        sleep(1)
        snapshot("ai-2-on-device-card")
        app.webViews.firstMatch.swipeDown()

        // The free preview: the verdict and a taste, the rest locked.
        tapWeb(preview)
        let locked = app.webViews.staticTexts["The full report has more"]
        XCTAssertTrue(locked.waitForExistence(timeout: 90), "no preview report")
        sleep(1)
        snapshot("ai-3-preview")
        app.webViews.firstMatch.swipeUp()
        sleep(1)
        snapshot("ai-4-preview-locked")

        // Unlock → the paywall → "Already Pro on the web?" → email → code.
        let unlock = app.webViews.buttons["Unlock the full report"].firstMatch
        XCTAssertTrue(unlock.waitForExistence(timeout: 10))
        tapWeb(unlock)
        let webLink = app.buttons["paywall-web-unlock"]
        XCTAssertTrue(webLink.waitForExistence(timeout: 30), "no paywall link")
        sleep(2)
        snapshot("ai-5-paywall")
        webLink.tap()
        let field = app.textFields["web-unlock-email"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(Self.email)
        snapshot("ai-6-unlock-email")
        app.buttons["web-unlock-send"].tap()
        let codeField = app.textFields["web-unlock-code"]
        XCTAssertTrue(codeField.waitForExistence(timeout: 30), "no code step")
        snapshot("ai-7-unlock-code")
        let code = try await Self.latestCode()
        codeField.tap()
        codeField.typeText(code)
        // Six digits unlock by themselves; the paywall closes once Pro.
        XCTAssertTrue(codeField.waitForNonExistence(timeout: 30), "not unlocked")
        XCTAssertTrue(webLink.waitForNonExistence(timeout: 30), "the paywall stayed")

        // Pro: a new reading is the full one.
        let newReading = app.buttons["New reading"]
        XCTAssertTrue(newReading.waitForExistence(timeout: 15))
        newReading.tap()
        let full = app.webViews.buttons["Get my AI report"]
        XCTAssertTrue(full.waitForExistence(timeout: 30), "no Pro cloud button")
        sleep(1)
        snapshot("ai-8-pro-choose")
        tapWeb(full)
        XCTAssertTrue(app.webViews.staticTexts["Keep talking"].waitForExistence(timeout: 90), "no full report with coach")
        XCTAssertFalse(app.webViews.staticTexts["The full report has more"].exists, "still a preview")
        sleep(1)
        snapshot("ai-9-full-report")

        // The coach: help with a reply, from Leo's side.
        let leo = app.webViews.buttons["Leo"].firstMatch
        if leo.waitForExistence(timeout: 5) { tapWeb(leo) }
        // The coach's kinds are radio buttons on the page.
        tapWeb(app.webViews.descendants(matching: .any)["Help me reply"].firstMatch)
        let draft = app.webViews.textViews.firstMatch
        XCTAssertTrue(draft.waitForExistence(timeout: 10))
        draft.tap()
        draft.typeText("can we finally meet on thursday or not")
        tapWeb(app.webViews.buttons["Send"])
        XCTAssertTrue(
            app.webViews.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Why:'")).firstMatch.waitForExistence(timeout: 60),
            "no coach reply"
        )
        sleep(1)
        snapshot("ai-10-coach")

        // Settings: Pro from the website, for this email.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let settings = app.buttons["Settings"]
        if settings.waitForExistence(timeout: 10) {
            settings.tap()
            XCTAssertTrue(app.staticTexts[Self.email].waitForExistence(timeout: 10), "no web Pro in Settings")
            sleep(1)
            snapshot("ai-11-settings")
            app.buttons["Done"].tap()
        }

        // The AI tools, under Situations.
        app.cells.firstMatch.tap()
        let tools = button(startingWith: "Tools")
        XCTAssertTrue(tools.waitForExistence(timeout: 30))
        waitUntil(tools.isEnabled, timeout: 60, "the chat to load")
        tools.tap()
        let reply = app.buttons["tool-what-to-reply"]
        for _ in 0..<4 where !reply.isHittable { app.swipeUp() }
        sleep(1)
        snapshot("ai-12-tools")
        reply.tap()
        XCTAssertTrue(app.webViews.buttons["Whole chat"].firstMatch.waitForExistence(timeout: 30))
        sleep(1)
        snapshot("ai-13-what-to-reply")
    }

    // MARK: - The emulators

    private static func emulatorsRunning() async -> Bool {
        var request = URLRequest(url: URL(string: "\(firestore)/subscriptions?pageSize=1")!)
        request.timeoutInterval = 3
        request.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        guard let (_, response) = try? await URLSession.shared.data(for: request) else { return false }
        return (response as? HTTPURLResponse)?.statusCode == 200
    }

    /// A made-up Stripe subscription for the test's address, paid up for 20 days.
    private static func seedSubscription() async throws {
        let expires = ISO8601DateFormatter().string(from: Date().addingTimeInterval(20 * 24 * 3600))
        let fields: [String: Any] = [
            "email": ["stringValue": email],
            "emailLower": ["stringValue": email],
            "subscriptionId": ["stringValue": "sub_ios_uitest"],
            "customerId": ["stringValue": "cus_ios_uitest"],
            "expiresAt": ["timestampValue": expires],
        ]
        var request = URLRequest(url: URL(string: "\(firestore)/subscriptions/cus_ios_uitest")!)
        request.httpMethod = "PATCH"
        request.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["fields": fields])
        _ = try await URLSession.shared.data(for: request)
    }

    /// The code from the newest email the function queued for the address.
    private static func latestCode() async throws -> String {
        var request = URLRequest(url: URL(string: "\(firestore)/mail?pageSize=300")!)
        request.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        for _ in 0..<20 {
            let (data, _) = try await URLSession.shared.data(for: request)
            let documents = ((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["documents"] as? [[String: Any]]) ?? []
            let mine = documents
                .filter { (($0["fields"] as? [String: Any])?["to"] as? [String: Any])?["stringValue"] as? String == email }
                .sorted { ($0["createTime"] as? String ?? "") < ($1["createTime"] as? String ?? "") }
            if let subject = (((mine.last?["fields"] as? [String: Any])?["message"] as? [String: Any])?["mapValue"] as? [String: Any])
                .flatMap({ ($0["fields"] as? [String: Any])?["subject"] as? [String: Any] })?["stringValue"] as? String,
               let code = subject.split(separator: " ").last, code.count == 6 {
                return String(code)
            }
            try await Task.sleep(for: .seconds(1))
        }
        throw XCTSkip("no code email in the Firestore emulator")
    }

    // MARK: - Helpers

    private func openSampleChat() {
        let tryIt = app.buttons["Try it with a sample chat"]
        if tryIt.waitForExistence(timeout: 15) {
            tryIt.tap()
        } else {
            app.buttons["Add chat"].tap()
            app.buttons["Add the sample chat"].tap()
        }
        if !app.buttons["AI analysis"].waitForExistence(timeout: 30) {
            let row = app.cells.firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "the sample chat was not added")
            row.tap()
        }
    }

    /// A tap on the page lands only once the page has stopped scrolling:
    /// XCUITest scrolls an element into view and taps while it still glides,
    /// and the page never gets the tap. So scroll it on screen first, and let
    /// it settle.
    private func tapWeb(_ element: XCUIElement) {
        let page = app.webViews.firstMatch
        for _ in 0..<8 where !element.isHittable {
            element.frame.minY > app.frame.midY ? page.swipeUp(velocity: .slow) : page.swipeDown(velocity: .slow)
        }
        sleep(1)
        element.tap()
    }

    private func button(startingWith prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    private func waitUntil(_ condition: @autoclosure () -> Bool, timeout: TimeInterval, _ what: String) {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { return XCTFail("timed out waiting for \(what)") }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
    }

    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
