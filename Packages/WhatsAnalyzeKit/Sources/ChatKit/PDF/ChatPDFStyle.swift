import Foundation

/// The looks the chat-to-PDF tool offers, verbatim from `utils/pdf/chatStyles.ts`
/// so a PDF made in the app matches one made on the web. Colours are hex
/// strings; the app turns them into `UIColor`.
public struct ChatPDFStyle: Sendable, Hashable, Identifiable {
    public enum ID: String, Sendable, CaseIterable, Codable {
        case iphoneLight = "iphone-light", iphoneDark = "iphone-dark"
        case androidLight = "android-light", androidDark = "android-dark"
        case ink, romance, vintage, midnight, pastel, contrast
        /// The reader's own four colours (`ChatPDFOptions.colors`).
        case custom
    }

    public var id: ID
    public var page: String
    public var header: String
    public var headerText: String
    public var bubbleIn: String
    public var bubbleOut: String
    public var text: String
    public var textOut: String?
    public var muted: String
    public var mutedOut: String?
    public var dayBackground: String
    public var dayText: String
    public var systemBackground: String
    public var systemText: String
    public var folio: String
    public var radius: Double
    public var dayRadius: Double
    /// Names in participant colours (off for the ink saver).
    public var colorNames: Bool
    public var name: String
    /// Printed in full only with Pro or a purchase for this chat.
    public var isPro: Bool

    public static let all: [ChatPDFStyle] = [
        .init(id: .iphoneLight, page: "#efeae2", header: "#f6f6f6", headerText: "#111b21", bubbleIn: "#ffffff", bubbleOut: "#d9fdd3", text: "#111b21", muted: "#667781", mutedOut: "#4f6550", dayBackground: "#ffffff", dayText: "#54656f", systemBackground: "#fff3c4", systemText: "#54656f", folio: "#56656e", radius: 16, dayRadius: 12, colorNames: true, name: "#1f7aec"),
        .init(id: .iphoneDark, page: "#0b0b0b", header: "#1c1c1e", headerText: "#f2f2f7", bubbleIn: "#262628", bubbleOut: "#005c4b", text: "#e9edef", muted: "#a3adb4", mutedOut: "#c4dfd8", dayBackground: "#1c1c1e", dayText: "#c7c7cc", systemBackground: "#2c2a1e", systemText: "#e6d38a", folio: "#8e8e93", radius: 16, dayRadius: 12, colorNames: true, name: "#53bdeb"),
        .init(id: .androidLight, page: "#efeae2", header: "#008069", headerText: "#ffffff", bubbleIn: "#ffffff", bubbleOut: "#e7ffdb", text: "#111b21", muted: "#667781", mutedOut: "#506452", dayBackground: "#e1f2fb", dayText: "#54656f", systemBackground: "#ffeecd", systemText: "#54656f", folio: "#56656e", radius: 8, dayRadius: 6, colorNames: true, name: "#1f7aec"),
        .init(id: .androidDark, page: "#0b141a", header: "#1f2c34", headerText: "#e9edef", bubbleIn: "#202c33", bubbleOut: "#005c4b", text: "#e9edef", muted: "#8696a0", mutedOut: "#b9d8d1", dayBackground: "#182229", dayText: "#8696a0", systemBackground: "#182229", systemText: "#ffd279", folio: "#8696a0", radius: 8, dayRadius: 6, colorNames: true, name: "#53bdeb"),
        .init(id: .ink, page: "#ffffff", header: "#ffffff", headerText: "#000000", bubbleIn: "#f1f1f1", bubbleOut: "#e2e2e2", text: "#000000", muted: "#555555", dayBackground: "#ffffff", dayText: "#555555", systemBackground: "#ffffff", systemText: "#555555", folio: "#666666", radius: 6, dayRadius: 4, colorNames: false, name: "#000000"),
        .init(id: .romance, page: "#fff1f2", header: "#ffe4e6", headerText: "#4c0519", bubbleIn: "#ffffff", bubbleOut: "#fecdd3", text: "#3f0d1a", textOut: "#3f0d1a", muted: "#8a4b5a", mutedOut: "#6e2c3c", dayBackground: "#ffe4e6", dayText: "#881337", systemBackground: "#fff7ed", systemText: "#7c2d12", folio: "#7f4554", radius: 18, dayRadius: 12, colorNames: true, name: "#be123c", isPro: true),
        .init(id: .vintage, page: "#f4ecd8", header: "#e8dcc0", headerText: "#3b2f1e", bubbleIn: "#fbf6ea", bubbleOut: "#e6d5b0", text: "#2f2516", muted: "#5f4f35", mutedOut: "#4f4029", dayBackground: "#e8dcc0", dayText: "#4f4029", systemBackground: "#efe3c7", systemText: "#4f4029", folio: "#5a4a31", radius: 6, dayRadius: 4, colorNames: false, name: "#7c4a1e", isPro: true),
        .init(id: .midnight, page: "#0f172a", header: "#1e293b", headerText: "#e2e8f0", bubbleIn: "#1e293b", bubbleOut: "#3730a3", text: "#e2e8f0", textOut: "#eef2ff", muted: "#a5b4c8", mutedOut: "#d6dcfe", dayBackground: "#1e293b", dayText: "#cbd5e1", systemBackground: "#1e293b", systemText: "#fcd34d", folio: "#94a3b8", radius: 14, dayRadius: 10, colorNames: true, name: "#93c5fd", isPro: true),
        .init(id: .pastel, page: "#f0f9ff", header: "#e0f2fe", headerText: "#0c4a6e", bubbleIn: "#ffffff", bubbleOut: "#dcfce7", text: "#1f2937", muted: "#57606d", mutedOut: "#3a5543", dayBackground: "#f3e8ff", dayText: "#6b21a8", systemBackground: "#fef9c3", systemText: "#713f12", folio: "#525b68", radius: 20, dayRadius: 14, colorNames: true, name: "#7c3aed", isPro: true),
        .init(id: .contrast, page: "#ffffff", header: "#000000", headerText: "#ffffff", bubbleIn: "#e5e5e5", bubbleOut: "#000000", text: "#000000", textOut: "#ffffff", muted: "#333333", mutedOut: "#d4d4d4", dayBackground: "#000000", dayText: "#ffffff", systemBackground: "#ffffff", systemText: "#000000", folio: "#333333", radius: 4, dayRadius: 2, colorNames: false, name: "#000000", isPro: true),
    ]

    /// Stands for the reader's own colours; drawn from the web's starting ones.
    public static let custom = ChatPDFStyle(id: .custom, page: "#f3e8ff", header: "#f3e8ff", headerText: "#1f2937", bubbleIn: "#ffffff", bubbleOut: "#e9d5ff", text: "#1f2937", muted: "#57606d", dayBackground: "#ffffff", dayText: "#57606d", systemBackground: "#ffffff", systemText: "#57606d", folio: "#57606d", radius: 16, dayRadius: 12, colorNames: true, name: "#7c3aed", isPro: true)

    public static func style(_ id: ID) -> ChatPDFStyle { all.first { $0.id == id } ?? custom }

    /// The look's name as the website shows it (`pdfTool.style.*`).
    public var displayName: String {
        switch id {
        case .iphoneLight: "iPhone light"
        case .iphoneDark: "iPhone dark"
        case .androidLight: "Android light"
        case .androidDark: "Android dark"
        case .ink: "Ink saver"
        case .romance: "Romance"
        case .vintage: "Vintage"
        case .midnight: "Midnight"
        case .pastel: "Pastel"
        case .contrast: "High contrast"
        case .custom: "Custom"
        }
    }

    init(id: ID, page: String, header: String, headerText: String, bubbleIn: String, bubbleOut: String, text: String, textOut: String? = nil, muted: String, mutedOut: String? = nil, dayBackground: String, dayText: String, systemBackground: String, systemText: String, folio: String, radius: Double, dayRadius: Double, colorNames: Bool, name: String, isPro: Bool = false) {
        self.id = id; self.page = page; self.header = header; self.headerText = headerText
        self.bubbleIn = bubbleIn; self.bubbleOut = bubbleOut; self.text = text; self.textOut = textOut
        self.muted = muted; self.mutedOut = mutedOut; self.dayBackground = dayBackground; self.dayText = dayText
        self.systemBackground = systemBackground; self.systemText = systemText; self.folio = folio
        self.radius = radius; self.dayRadius = dayRadius; self.colorNames = colorNames; self.name = name; self.isPro = isPro
    }
}

/// Participant colours, `chatColors` in `utils/colors.js`.
public enum ChatPalette {
    public static let people = ["#21a68d", "#eb6834", "#2a78d6", "#eda100", "#008300", "#e87ba4", "#4a3aa7", "#e34948"]
    public static let others = "#64748b"
    public static let accent = "#21a68d"

    public static func color(for index: Int) -> String { people[index % people.count] }
}

/// The PDF tool's choices, a subset of the web's `ChatViewOptions`
/// (`utils/pdf/chatStyles.ts`) with the same names and values. The PDF itself
/// is made by the web app's own code in the app's web view (WebEmbed/), which
/// takes `webOptions` as is.
public struct ChatPDFOptions: Sendable, Hashable, Codable {
    /// The free PDF's length, `CHAT_SAMPLE_COUNT` on the web.
    public static let sampleCount = 100

    public enum TextSize: String, Sendable, CaseIterable, Codable { case s, m, l }
    public enum Font: String, Sendable, CaseIterable, Codable { case `default`, serif, rounded, typewriter }
    public enum Paper: String, Sendable, CaseIterable, Codable { case a4, letter, a5 }

    /// Set it with `choose(_:)`, which also keeps `baseStyle`.
    public var style: ChatPDFStyle.ID = .iphoneLight
    /// The free look a Pro look falls back to without full access: the last
    /// free one chosen, as on the web.
    public var baseStyle: ChatPDFStyle.ID = .iphoneLight
    public var textSize: TextSize = .m
    public var showTimes = true
    public var showNames = false
    /// Whose messages sit on the right; nil lets the web pick the most active
    /// person, as `ChatPdfTool.vue` does.
    public var me: String?
    public var font: Font = .default
    public var paper: Paper = .a4
    /// One chapter per month, like a book.
    public var book = false
    public var hideSystem = false
    /// The analysis pages after the cover.
    public var analysis = true
    /// With `book`: quiet months continue on the page before.
    public var bookCompact = false
    /// Photos, video pictures and voice messages in the pages.
    public var showMedia = true
    public var coverTitle = ""
    public var dedication = ""
    /// The cover's background, as hex; nil uses the look's page colour.
    public var coverColor: String?
    public var coverFaces = true
    /// Whether the picture itself is given to the web code (`PDFImages` in the app).
    public var coverPhoto = false
    /// The look `.custom`'s colours, as hex (`CustomColors`).
    public var colors = Colors()
    public var background = Background.none
    /// How far a background photo is faded, 0–0.9.
    public var backgroundDim = 0.55
    /// Participants with a picture of their own.
    public var avatars: Set<String> = []
    /// Only messages from and to these days, "2026-12-28"; empty for no limit.
    public var from = ""
    public var to = ""

    public struct Colors: Sendable, Hashable, Codable {
        public var page = "#f3e8ff"
        public var bubbleIn = "#ffffff"
        public var bubbleOut = "#e9d5ff"
        public var accent = "#7c3aed"
        public init() {}
    }

    public enum Background: String, Sendable, CaseIterable, Codable {
        case none, dots, hearts, stars, grid, waves, confetti, photo
    }

    public init() {}

    /// The web's starting options for a chat (`startingOptions` in
    /// `ChatPdfTool.vue`): names on in groups, the region's usual paper.
    public init(participantCount: Int, regionCode: String?) {
        showNames = participantCount > 2
        paper = Self.defaultPaper(regionCode: regionCode)
    }

    /// US Letter where it is the usual paper, A4 everywhere else
    /// (`utils/pdf/paperDefault.ts`).
    public static func defaultPaper(regionCode: String?) -> Paper {
        guard let regionCode else { return .a4 }
        return letterRegions.contains(regionCode.uppercased()) ? .letter : .a4
    }

    static let letterRegions: Set<String> = ["US", "CA", "MX", "PH", "CL", "CO", "VE"]

    public mutating func choose(_ id: ChatPDFStyle.ID) {
        style = id
        if !ChatPDFStyle.style(id).isPro { baseStyle = id }
    }

    /// Anything only Pro or a purchase prints (`isPremiumDesign`).
    public var isPremiumDesign: Bool {
        ChatPDFStyle.style(style).isPro
            || font != .default
            || book
            || !coverTitle.trimmingCharacters(in: .whitespaces).isEmpty
            || !dedication.trimmingCharacters(in: .whitespaces).isEmpty
            || coverColor != nil || coverPhoto || !coverFaces
            || background != .none
            || !avatars.isEmpty
    }

    /// As JSON for the web code; unset values keep the web's defaults.
    public var webOptions: [String: Any] {
        var options: [String: Any] = [
            "style": style.rawValue,
            "baseStyle": baseStyle.rawValue,
            "textSize": textSize.rawValue,
            "showTimes": showTimes,
            "showNames": showNames,
            "font": font.rawValue,
            "paper": paper.rawValue,
            "book": book,
            "bookCompact": bookCompact,
            "showMedia": showMedia,
            "colors": ["page": colors.page, "bubbleIn": colors.bubbleIn, "bubbleOut": colors.bubbleOut, "accent": colors.accent],
            "wallpaper": [
                "kind": background == .none ? "none" : background == .photo ? "photo" : "pattern",
                "pattern": background == .none || background == .photo ? "dots" : background.rawValue,
                "dim": backgroundDim,
            ],
            "avatars": avatars.sorted(),
            "from": from,
            "to": to,
            "hideSystem": hideSystem,
            "analysis": analysis,
            "cover": ["title": coverTitle, "dedication": dedication, "color": coverColor.map { $0 as Any } ?? NSNull(), "photo": coverPhoto, "faces": coverFaces],
        ]
        if let me { options["me"] = me }
        return options
    }
}
