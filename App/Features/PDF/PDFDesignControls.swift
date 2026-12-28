import ChatKit
import PhotosUI
import SwiftUI
import UIKit

/// The pictures of a PDF's design, as JPEG: the web code gets them as data
/// URLs (WebEmbed's `src/pdfImages.ts`).
struct PDFImages: Hashable {
    var background: Data?
    var cover: Data?
    var avatars: [String: Data] = [:]

    var web: [String: Any] {
        func url(_ data: Data) -> String { "data:image/jpeg;base64,\(data.base64EncodedString())" }
        var images: [String: Any] = ["avatars": avatars.mapValues(url)]
        if let background { images["background"] = url(background) }
        if let cover { images["cover"] = url(cover) }
        return images
    }
}

extension ChatPDFOptions.Background {
    /// As the website names them (`pdfTool.design.pattern.*`).
    var name: LocalizedStringResource {
        switch self {
        case .none: LocalizedStringResource("None", table: "PDFDesign")
        case .dots: LocalizedStringResource("Dots", table: "PDFDesign")
        case .hearts: LocalizedStringResource("Hearts", table: "PDFDesign")
        case .stars: LocalizedStringResource("Stars", table: "PDFDesign")
        case .grid: LocalizedStringResource("Grid", table: "PDFDesign")
        case .waves: LocalizedStringResource("Waves", table: "PDFDesign")
        case .confetti: LocalizedStringResource("Confetti", table: "PDFDesign")
        case .photo: LocalizedStringResource("Your photo", table: "PDFDesign")
        }
    }
}

/// A colour of the design, kept as the web code's hex string.
struct PDFColorPicker: View {
    private let title: LocalizedStringKey
    @Binding private var hex: String

    init(_ title: LocalizedStringKey, hex: Binding<String>) {
        self.title = title
        _hex = hex
    }

    var body: some View {
        ColorPicker(
            selection: Binding(get: { Color(hex: hex) }, set: { hex = Self.hex(of: $0) }),
            supportsOpacity: false
        ) {
            Text(title, tableName: "PDFDesign")
        }
    }

    private static func hex(of color: Color) -> String {
        var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: nil)
        // A wide-gamut colour can lie outside 0–1.
        let parts = [red, green, blue].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", parts[0], parts[1], parts[2])
    }
}

/// A picture from the photo library, and its removal.
struct PDFPhotoPicker: View {
    private let title: Text
    @Binding private var image: Data?
    @State private var picked: PhotosPickerItem?

    init(_ title: LocalizedStringKey, image: Binding<Data?>) {
        self.title = Text(title, tableName: "PDFDesign")
        _image = image
    }

    init(verbatim title: String, image: Binding<Data?>) {
        self.title = Text(verbatim: title)
        _image = image
    }

    var body: some View {
        HStack {
            PhotosPicker(selection: $picked, matching: .images) {
                HStack(spacing: 12) {
                    if let image, let shown = UIImage(data: image) {
                        Image(uiImage: shown)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 36, height: 36)
                            .clipShape(.rect(cornerRadius: 8))
                    } else {
                        Image(systemName: "photo.badge.plus").frame(width: 36, height: 36)
                    }
                    title
                }
            }
            if image != nil {
                Spacer()
                Button(role: .destructive) {
                    image = nil
                    picked = nil
                } label: {
                    Label { Text("Remove photo", tableName: "PDFDesign") } icon: { Image(systemName: "trash") }
                        .labelStyle(.iconOnly)
                }
            }
        }
        // Two buttons in one row: each only its own tap.
        .buttonStyle(.borderless)
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self), let photo = UIImage(data: data) else { return }
                image = Self.jpeg(photo)
            }
        }
    }

    /// Large enough for a printed page, small enough to hand to the web view.
    private static func jpeg(_ photo: UIImage) -> Data? {
        let scale = min(1, 1800 / max(photo.size.width, photo.size.height))
        let size = CGSize(width: photo.size.width * scale, height: photo.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) { _ in
            photo.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

/// The first or last day the PDF covers ("2026-12-28"; the chat's own first
/// or last day means no limit).
struct PDFDayPicker: View {
    private let title: LocalizedStringKey
    @Binding private var day: String
    private let unset: Date
    private let range: ClosedRange<Date>

    init(_ title: LocalizedStringKey, day: Binding<String>, unset: Date, in range: ClosedRange<Date>) {
        self.title = title
        _day = day
        self.unset = unset
        self.range = range
    }

    /// As the web code compares days: in the phone's own time zone.
    private static let format = {
        let format = DateFormatter()
        format.calendar = Calendar(identifier: .gregorian)
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        return format
    }()

    var body: some View {
        DatePicker(
            selection: Binding(
                get: { Self.format.date(from: day) ?? unset },
                set: { day = Calendar.current.isDate($0, inSameDayAs: unset) ? "" : Self.format.string(from: $0) }
            ),
            in: Calendar.current.startOfDay(for: range.lowerBound)...range.upperBound,
            displayedComponents: .date
        ) {
            Text(title, tableName: "PDFDesign")
        }
    }
}
