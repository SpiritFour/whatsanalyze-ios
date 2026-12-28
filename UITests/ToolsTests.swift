import XCTest

/// Every tool and the analysis' AI ways in, on the sample chat: the AI
/// chips and the "Look closer" lenses open the AI screen, and each tool in
/// the Tools list opens its screen. Each screen is attached as a screenshot
/// (`scripts/sim.sh test` exports them): look at them, as a page can be
/// reached and still look wrong.
// XCUITest's API is main-actor isolated in Swift 6.
@MainActor
final class ToolsTests: XCTestCase {
    private var app: XCUIApplication!

    /// The tools, by their rows' identifiers (`ChatTool`'s raw values), and
    /// what each opens: the site's tool page or one of the app's screens.
    private let tools: [(id: String, screen: String)] = [
        ("same-fight-again", "AI reading"),
        ("always-texting-first", "Always texting first?"),
        ("losing-interest", "Losing interest?"),
        ("what-to-reply", "What should I reply?"),
        ("ai-chat-analyzer", "AI reading"),
        ("inactivity", "Inactivity report"),
        ("message-counter", "Message counter"),
        ("word-counter", "Word counter"),
        ("chat-heatmap", "Activity heatmap"),
        ("whatsapp-to-pdf", "PDF"),
        ("court-evidence", "PDF"),
        ("proof-of-relationship", "PDF"),
    ]

    func testAnalysisAIAndLenses() {
        openSampleChat()

        // The AI card, right under the results' title.
        let chip = webElement("Who puts more effort into this chat?")
        XCTAssertTrue(chip.waitForExistence(timeout: 30), "no AI chips on the analysis")
        snapshot("ai-1-chips")
        chip.tap()
        assertAIScreen("ai-2-from-chip")

        // "Look closer": each lens, then its question for the AI.
        let textingFirst = webElement("Always texting first?")
        XCTAssertTrue(textingFirst.waitForExistence(timeout: 30), "no lenses on the analysis")
        scrollTo(textingFirst)
        textingFirst.tap()
        let effort = webElement("Ask who puts in more effort")
        XCTAssertTrue(effort.waitForExistence(timeout: 15), "the texting-first lens did not open")
        snapshot("lens-1-texting-first")
        scrollTo(effort)
        effort.tap()
        assertAIScreen("lens-2-texting-first-ai")

        let losingInterest = webElement("Are they losing interest?")
        scrollTo(losingInterest)
        losingInterest.tap()
        let ask = webElement("Ask the AI about this chat")
        XCTAssertTrue(ask.waitForExistence(timeout: 15), "the losing-interest lens did not open")
        snapshot("lens-3-losing-interest")
        scrollTo(ask)
        ask.tap()
        assertAIScreen("lens-4-losing-interest-ai")
    }

    func testEveryTool() {
        openSampleChat()
        let toolsCard = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tools'")).firstMatch
        toolsCard.tap()
        XCTAssertTrue(app.navigationBars["Tools"].waitForExistence(timeout: 15), "no Tools screen")
        snapshot("tools-0-list")

        for (index, tool) in tools.enumerated() {
            let row = app.buttons["tool-\(tool.id)"]
            if !row.waitForExistence(timeout: 5) || !row.isHittable {
                app.swipeUp()
            }
            XCTAssertTrue(row.waitForExistence(timeout: 10), "no \(tool.id) row")
            row.tap()
            XCTAssertTrue(
                app.navigationBars[tool.screen].waitForExistence(timeout: 30),
                "\(tool.id) did not open \(tool.screen)"
            )
            // A tool page shows its results once worked out.
            _ = app.staticTexts["Working it out…"].waitForNonExistence(timeout: 30)
            sleep(2)
            if tool.id == "court-evidence" || tool.id == "proof-of-relationship" {
                XCTAssertTrue(app.buttons["Court transcript"].isSelected, "\(tool.id) did not open the court transcript")
            }
            snapshot("tools-\(index + 1)-\(tool.id)")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.navigationBars["Tools"].waitForExistence(timeout: 15))
        }
    }

    /// The sample's AI reading was made in advance: shown without the
    /// network, in the chat's AI tab.
    func testSampleReading() {
        openSampleChat()
        app.buttons["AI analysis"].tap()
        let effort = webElement("Who puts more effort into this chat?")
        XCTAssertTrue(effort.waitForExistence(timeout: 30), "no questions in the AI tab")
        snapshot("reading-1-questions")
        scrollTo(effort)
        effort.tap()
        let show = webElement("Show the AI reading")
        XCTAssertTrue(show.waitForExistence(timeout: 15), "no premade reading offered")
        scrollTo(show)
        show.tap()
        let title = app.webViews.staticTexts["What the AI sees in your chat"]
        XCTAssertTrue(title.waitForExistence(timeout: 60), "no reading")
        sleep(2)
        snapshot("reading-2-report")
        for index in 3...5 {
            app.webViews.element(boundBy: 0).swipeUp()
            sleep(1)
            snapshot("reading-\(index)-report")
        }
        // The statistics are still there.
        app.buttons["Statistics"].tap()
        XCTAssertFalse(app.staticTexts["Preparing your analysis…"].exists)
    }

    /// The story to its last slide.
    func testWrappedToTheEnd() {
        openSampleChat()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Wrapped'")).firstMatch.tap()
        let unwrap = app.buttons["Unwrap it"]
        if unwrap.waitForExistence(timeout: 15) { unwrap.tap() }
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 30), "no Wrapped story")
        sleep(3)

        // Tap through the slides (the right side goes on) to the finale.
        let last = webElement("Make your own Wrapped")
        var taps = 0
        while !last.exists, taps < 60 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
            sleep(1)
            taps += 1
        }
        XCTAssertTrue(last.waitForExistence(timeout: 10), "the last slide did not come")
        snapshot("wrapped-1-finale")
    }

    /// From a chat's PDF the paywall also offers that chat alone; Subscribe
    /// must be there without scrolling.
    func testPaywallFromAPDF() {
        openSampleChat()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'PDF'")).firstMatch.tap()
        let pro = app.buttons["Get Pro"]
        XCTAssertTrue(pro.waitForExistence(timeout: 30), "no way to Pro on the PDF screen")
        pro.tap()
        let subscribe = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Subscribe'")).firstMatch
        XCTAssertTrue(subscribe.waitForExistence(timeout: 30), "the plans did not load")
        let web = app.buttons["paywall-web-unlock"]
        XCTAssertTrue(web.exists)
        sleep(1)
        snapshot("paywall-pdf")
        XCTAssertLessThanOrEqual(subscribe.frame.maxY, web.frame.minY + 1, "Subscribe is covered")
    }

    /// A pasted message needs no chat: from the library.
    func testReplyWithoutAChat() {
        openSampleChat()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let reply = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'What should I reply?'")).firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 15), "no reply tool in the library")
        snapshot("library")
        reply.tap()
        XCTAssertTrue(webElement("Suggest a reply").waitForExistence(timeout: 30), "no paste box")
        sleep(1)
        snapshot("reply-paste")
    }

    // MARK: - Helpers

    private func openSampleChat() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        let tryIt = app.buttons["Try it with a sample chat"]
        if tryIt.waitForExistence(timeout: 15) {
            tryIt.tap()
        } else {
            app.buttons["Add chat"].tap()
            app.buttons["Add the sample chat"].tap()
        }
        // Adding a chat opens it; from the menu it may land in the library.
        let pdf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'PDF'")).firstMatch
        if !pdf.waitForExistence(timeout: 30) {
            let row = app.cells.firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "the sample chat was not added")
            row.tap()
            XCTAssertTrue(pdf.waitForExistence(timeout: 30), "no PDF card")
        }
        let deadline = Date().addingTimeInterval(60)
        while !pdf.isEnabled, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        // The analysis is worked out in its web view; on a cold simulator
        // that takes a while.
        let started = Date()
        let preparing = app.staticTexts["Preparing your analysis…"]
        XCTAssertTrue(preparing.waitForNonExistence(timeout: 180), "the analysis did not show")
        let note = XCTAttachment(string: String(format: "analysis shown after %.0f s", Date().timeIntervalSince(started)))
        note.name = "analysis-time"
        note.lifetime = .keepAlways
        add(note)
        sleep(2) // the charts finish drawing
    }

    /// A link or button in a web page, by its text (Wrapped's starts with ✨).
    /// A button with `aria-pressed` (the lenses' chips) is a switch.
    private func webElement(_ label: String) -> XCUIElement {
        let types: [XCUIElement.ElementType] = [.button, .link, .switch, .toggle]
        return app.webViews.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ AND elementType IN %@", label, types.map(\.rawValue)))
            .firstMatch
    }

    /// The analysis scrolls with the chat screen, not by itself. Its web
    /// view is as tall as the page, so XCUITest calls an element far below
    /// the screen hittable and taps the screen's edge instead: this scrolls
    /// until the element is on screen. A tap while the screen still glides
    /// only stops it, so each swipe waits for it to settle.
    private func scrollTo(_ element: XCUIElement) {
        let screen = app.windows.firstMatch.frame
        var swipes = 0
        while swipes < 20 {
            let frame = element.frame
            if frame.minY > screen.minY + 140, frame.maxY < screen.maxY - 140 { break }
            if frame.midY > screen.midY {
                app.swipeUp(velocity: .slow)
            } else {
                app.swipeDown(velocity: .slow)
            }
            swipes += 1
            sleep(2)
        }
        sleep(1)
    }

    private func assertAIScreen(_ name: String) {
        XCTAssertTrue(app.navigationBars["AI reading"].waitForExistence(timeout: 15), "the AI screen did not open")
        sleep(2)
        snapshot(name)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["AI reading"].waitForNonExistence(timeout: 10))
        // Back on the chat, its analysis is still there: not worked out again.
        sleep(1)
        XCTAssertFalse(app.staticTexts["Preparing your analysis…"].exists, "the analysis reloaded after the AI screen")
        snapshot("\(name)-back")
    }

    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
