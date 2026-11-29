import ChatKit
import UIKit

/// Draws the chat the way it looks on a phone into a vector PDF.
///
/// The web lays the chat out as HTML and transcribes it (`utils/pdf/`); here
/// TextKit measures and Core Graphics draws, which also gets colour emoji into
/// the PDF for free — the reason the web needs its Twemoji sprite.
///
/// Phase 1 covers bubbles, names, times, day separators, page furniture and
/// the free sample's outro. Cover page, analysis pages, photos, voice notes,
/// wallpapers and fonts follow (docs/PORTING_PLAN.md, phase 3).
@MainActor
struct ChatPDFRenderer {
    let chat: Chat
    let options: ChatPDFOptions
    let fullAccess: Bool

    private var style: ChatPDFStyle { ChatPDFStyle.style(options.printable(fullAccess: fullAccess).style) }

    private let margin: CGFloat = 36
    private let bubblePadding = UIEdgeInsets(top: 6, left: 10, bottom: 6, right: 10)
    /// Longer messages are split so one bubble always fits on a page.
    private let maxBubbleCharacters = 1800

    func render() throws -> URL {
        let size = options.paper.size
        let bounds = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: chat.title,
            kCGPDFContextCreator as String: "WhatsAnalyze",
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: bounds, format: format)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(Self.fileName(for: chat.title))
            .appendingPathExtension("pdf")

        try renderer.writePDF(to: url) { context in
            var layout = PageCursor(context: context, bounds: bounds, margin: margin, style: style, title: chat.title)
            layout.newPage()
            draw(into: &layout)
            if !fullAccess { drawOutro(into: &layout) }
            layout.finishPage()
        }
        return url
    }

    static func fileName(for title: String) -> String {
        let cleaned = title.components(separatedBy: CharacterSet(charactersIn: "/\\?%*|\"<>:")).joined()
        return cleaned.isEmpty ? "WhatsApp Chat" : "WhatsApp Chat - \(cleaned)"
    }

    // MARK: Messages

    private func draw(into page: inout PageCursor) {
        let participants = chat.participants
        let me = options.me ?? participants.dropFirst().first ?? participants.first
        let isGroup = participants.count > 2
        let calendar = Calendar.current
        var lastDay: Date?

        let timeFormatter = DateFormatter()
        timeFormatter.timeStyle = .short
        timeFormatter.dateStyle = .none
        let dayFormatter = DateFormatter()
        dayFormatter.dateStyle = .long
        dayFormatter.timeStyle = .none

        for message in options.messages(of: chat, fullAccess: fullAccess) {
            let day = calendar.startOfDay(for: message.date)
            if day != lastDay {
                drawDaySeparator(dayFormatter.string(from: message.date), into: &page)
                lastDay = day
            }
            if message.author == Chat.systemAuthor {
                drawSystem(message.message, into: &page)
                continue
            }
            let outgoing = message.author == me
            let nameIndex = participants.firstIndex(of: message.author ?? "") ?? 0
            for (index, chunk) in chunks(of: message.message).enumerated() {
                drawBubble(
                    text: chunk,
                    author: isGroup && !outgoing && index == 0 ? message.author : nil,
                    authorColor: UIColor(hex: style.colorNames ? ChatPalette.color(for: nameIndex) : style.name),
                    time: options.showTimes ? timeFormatter.string(from: message.date) : nil,
                    outgoing: outgoing,
                    into: &page
                )
            }
        }
    }

    private func chunks(of text: String) -> [String] {
        guard text.count > maxBubbleCharacters else { return [text] }
        var result: [String] = []
        var rest = Substring(text)
        while !rest.isEmpty {
            var end = rest.index(rest.startIndex, offsetBy: maxBubbleCharacters, limitedBy: rest.endIndex) ?? rest.endIndex
            if end != rest.endIndex, let space = rest[..<end].lastIndex(where: \.isWhitespace) { end = space }
            result.append(String(rest[..<end]))
            rest = rest[end...].drop(while: \.isWhitespace)
        }
        return result
    }

    private func font(_ scale: CGFloat = 1, weight: UIFont.Weight = .regular) -> UIFont {
        .systemFont(ofSize: CGFloat(options.textSize) * scale, weight: weight)
    }

    private func drawBubble(text: String, author: String?, authorColor: UIColor, time: String?, outgoing: Bool, into page: inout PageCursor) {
        let maxWidth = (page.contentWidth * 0.75).rounded()
        let textColor = UIColor(hex: outgoing ? (style.textOut ?? style.text) : style.text)
        let mutedColor = UIColor(hex: outgoing ? (style.mutedOut ?? style.muted) : style.muted)

        let body = NSMutableAttributedString()
        if let author {
            body.append(NSAttributedString(string: author + "\n", attributes: [.font: font(0.9, weight: .semibold), .foregroundColor: authorColor]))
        }
        body.append(NSAttributedString(string: text, attributes: [.font: font(), .foregroundColor: textColor]))

        let innerWidth = maxWidth - bubblePadding.left - bubblePadding.right
        let textBox = body.boundingRect(with: CGSize(width: innerWidth, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).integral
        let timeString = time.map { NSAttributedString(string: $0, attributes: [.font: font(0.75), .foregroundColor: mutedColor]) }
        let timeSize = timeString?.size() ?? .zero

        let width = min(maxWidth, max(textBox.width, timeSize.width) + bubblePadding.left + bubblePadding.right)
        let height = textBox.height + (time == nil ? 0 : timeSize.height + 2) + bubblePadding.top + bubblePadding.bottom

        page.ensureSpace(height + 4)
        let x = outgoing ? page.contentRight - width : page.contentLeft
        let rect = CGRect(x: x, y: page.y, width: width, height: height)
        UIColor(hex: outgoing ? style.bubbleOut : style.bubbleIn).setFill()
        UIBezierPath(roundedRect: rect, cornerRadius: min(CGFloat(style.radius), height / 2)).fill()

        body.draw(with: CGRect(x: rect.minX + bubblePadding.left, y: rect.minY + bubblePadding.top, width: innerWidth, height: textBox.height), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        timeString?.draw(at: CGPoint(x: rect.maxX - bubblePadding.right - timeSize.width, y: rect.maxY - bubblePadding.bottom - timeSize.height))
        page.y += height + 4
    }

    private func drawPill(_ text: String, background: String, foreground: String, radius: CGFloat, into page: inout PageCursor) {
        let string = NSAttributedString(string: text, attributes: [.font: font(0.8, weight: .medium), .foregroundColor: UIColor(hex: foreground)])
        let box = string.boundingRect(with: CGSize(width: page.contentWidth * 0.8, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil).integral
        let pillHeight = box.height + 8
        page.ensureSpace(pillHeight + 14)
        let placed = CGRect(x: page.bounds.midX - (box.width + 20) / 2, y: page.y + 6, width: box.width + 20, height: pillHeight)
        UIColor(hex: background).setFill()
        UIBezierPath(roundedRect: placed, cornerRadius: radius).fill()
        string.draw(with: placed.insetBy(dx: 10, dy: 4), options: [.usesLineFragmentOrigin], context: nil)
        page.y = placed.maxY + 8
    }

    private func drawDaySeparator(_ text: String, into page: inout PageCursor) {
        drawPill(text, background: style.dayBackground, foreground: style.dayText, radius: CGFloat(style.dayRadius), into: &page)
    }

    private func drawSystem(_ text: String, into page: inout PageCursor) {
        drawPill(Patterns.clean(text), background: style.systemBackground, foreground: style.systemText, radius: 8, into: &page)
    }

    private func drawOutro(into page: inout PageCursor) {
        page.newPage()
        let text = NSAttributedString(
            string: String(localized: "This free PDF shows the first \(ChatPDFOptions.sampleCount) messages.\nUnlock the whole chat in the WhatsAnalyze app."),
            attributes: [.font: font(1.4, weight: .semibold), .foregroundColor: UIColor(hex: style.text)]
        )
        let box = CGRect(x: page.contentLeft, y: page.bounds.midY - 60, width: page.contentWidth, height: 120)
        text.draw(with: box, options: [.usesLineFragmentOrigin], context: nil)
    }
}

/// Where the next thing goes, and the page furniture.
private struct PageCursor {
    let context: UIGraphicsPDFRendererContext
    let bounds: CGRect
    let margin: CGFloat
    let style: ChatPDFStyle
    let title: String
    var y: CGFloat = 0
    var pageNumber = 0

    var contentLeft: CGFloat { bounds.minX + margin }
    var contentRight: CGFloat { bounds.maxX - margin }
    var contentWidth: CGFloat { contentRight - contentLeft }
    private var headerHeight: CGFloat { 34 }
    private var bottom: CGFloat { bounds.maxY - margin }

    init(context: UIGraphicsPDFRendererContext, bounds: CGRect, margin: CGFloat, style: ChatPDFStyle, title: String) {
        self.context = context
        self.bounds = bounds
        self.margin = margin
        self.style = style
        self.title = title
    }

    mutating func ensureSpace(_ height: CGFloat) {
        if y + height > bottom { finishPage(); newPage() }
    }

    mutating func newPage() {
        context.beginPage()
        pageNumber += 1
        UIColor(hex: style.page).setFill()
        UIRectFill(bounds)
        UIColor(hex: style.header).setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: bounds.width, height: headerHeight))
        NSAttributedString(string: title, attributes: [
            .font: UIFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: UIColor(hex: style.headerText),
        ]).draw(at: CGPoint(x: contentLeft, y: 10))
        y = headerHeight + 12
    }

    func finishPage() {
        let folio = NSAttributedString(string: "\(pageNumber)", attributes: [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 9, weight: .regular),
            .foregroundColor: UIColor(hex: style.folio),
        ])
        folio.draw(at: CGPoint(x: bounds.midX - folio.size().width / 2, y: bounds.maxY - margin / 2 - 6))
    }
}
