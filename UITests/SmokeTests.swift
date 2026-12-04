import XCTest

/// What a first-time visitor does with the sample chat: add it, open its
/// analysis, the PDF screen, the paywall and the Wrapped story. Each screen
/// is attached as a screenshot (`scripts/sim.sh test` exports them), so a
/// reviewer — or an agent — can look at what the app showed, not only at
/// whether it got there.
// XCUITest's API is main-actor isolated in Swift 6.
@MainActor
final class SmokeTests: XCTestCase {
    private var app: XCUIApplication!

    func testSampleChatTour() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        addSampleChat()

        // Adding a chat opens it. From the menu (chats already there) it
        // may land in the library instead: then open the newest, at the top.
        let pdf = button(startingWith: "PDF")
        if !pdf.waitForExistence(timeout: 30) {
            let row = app.cells.firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "the sample chat was not added")
            row.tap()
            XCTAssertTrue(pdf.waitForExistence(timeout: 30), "no PDF card")
        }
        snapshot("1-chat-opened")

        // The action cards are enabled once the chat has loaded.
        waitUntil(pdf.isEnabled, timeout: 60, "the chat to load")
        sleep(3) // the web view draws its charts
        snapshot("2-analysis")

        pdf.tap()
        XCTAssertTrue(app.navigationBars["PDF"].waitForExistence(timeout: 30), "no PDF screen")
        XCTAssertTrue(app.staticTexts["Preview"].waitForExistence(timeout: 60), "no PDF preview")
        sleep(3)
        snapshot("3-pdf")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        let wrapped = button(containing: "Wrapped")
        XCTAssertTrue(wrapped.waitForExistence(timeout: 30), "no Wrapped card")
        wrapped.tap()

        // A fresh install has free stories: the start screen offers Pro too.
        let unwrap = app.buttons["Unwrap it"]
        XCTAssertTrue(unwrap.waitForExistence(timeout: 30), "no Wrapped start screen")
        snapshot("4-wrapped-start")

        app.buttons["Unlimited stories with Pro"].tap()
        XCTAssertTrue(
            app.staticTexts["WhatsAnalyze Pro"].waitForExistence(timeout: 30),
            "no paywall"
        )
        sleep(2) // the products load from StoreKit
        snapshot("5-paywall")
        // Two buttons say "Close": the paywall's (top left) and the story's
        // own, under the sheet. Tapping the wrong one leaves the paywall up
        // while everything below still "exists", so check it really went.
        let paywall = app.staticTexts["WhatsAnalyze Pro"]
        let closes = app.buttons.matching(NSPredicate(format: "label == 'Close'")).allElementsBoundByIndex
        closes.filter { $0.isHittable }.min { $0.frame.minX < $1.frame.minX }?.tap()
        if !paywall.waitForNonExistence(timeout: 5) {
            paywall.swipeDown(velocity: .fast)
        }
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 10), "the paywall did not close")

        XCTAssertTrue(unwrap.waitForExistence(timeout: 15))
        unwrap.tap()
        XCTAssertTrue(unwrap.waitForNonExistence(timeout: 15), "the story did not start")
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 30), "no Wrapped story")
        sleep(4)
        snapshot("6-wrapped-story")
    }

    // MARK: - Helpers

    private func addSampleChat() {
        let tryIt = app.buttons["Try it with a sample chat"]
        if tryIt.waitForExistence(timeout: 15) {
            tryIt.tap()
            return
        }
        // Chats from an earlier run: add the sample from the menu.
        app.buttons["Add chat"].tap()
        app.buttons["Add the sample chat"].tap()
    }

    private func button(startingWith prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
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
