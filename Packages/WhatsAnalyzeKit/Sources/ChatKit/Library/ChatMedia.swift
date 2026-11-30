import Foundation
import ZIPFoundation

/// One file of an export's media, as the library keeps it: a small preview
/// for photos and videos (made by the app, see `MediaPreviewer`), voice
/// messages as they are, everything else only by name.
public struct MediaItem: Sendable, Hashable, Codable {
    public enum Kind: String, Sendable, Codable, CaseIterable {
        case photo, video, voice, other

        /// By the file name's ending, as WhatsApp names its media.
        public static func of(_ name: String) -> Kind {
            switch (name as NSString).pathExtension.lowercased() {
            case "jpg", "jpeg", "png", "heic", "heif": .photo
            case "mp4", "mov", "m4v", "3gp": .video
            case "opus", "ogg", "oga", "m4a", "mp3", "aac", "amr", "wav": .voice
            default: .other
            }
        }
    }

    /// The file's name in the export, as the chat names it.
    public var name: String
    public var kind: Kind
    /// The kept file in the chat's media folder (a preview, or the voice
    /// message itself); nil when nothing is kept.
    public var file: String?
    /// Seconds, for videos (and voice messages where known).
    public var duration: Double?
    public var width: Int?
    public var height: Int?
    /// The size of the file in the export.
    public var originalBytes: Int64

    public init(name: String, kind: Kind, file: String? = nil, duration: Double? = nil, width: Int? = nil, height: Int? = nil, originalBytes: Int64) {
        self.name = name
        self.kind = kind
        self.file = file
        self.duration = duration
        self.width = width
        self.height = height
        self.originalBytes = originalBytes
    }
}

/// How many of each kind a chat has kept.
public struct MediaCounts: Sendable, Hashable, Codable {
    public var photos = 0
    public var videos = 0
    public var voice = 0
    public var other = 0

    public init() {}

    public init(_ items: [MediaItem]) {
        for item in items {
            switch item.kind {
            case .photo: photos += 1
            case .video: videos += 1
            case .voice: voice += 1
            case .other: other += 1
            }
        }
    }

    public var isEmpty: Bool { photos + videos + voice + other == 0 }
}

/// Makes the kept file for one media file of an export. The app's
/// implementation uses ImageIO and AVFoundation (not available on Linux);
/// tests use a stand-in.
public protocol MediaPreviewer: Sendable {
    /// `file` is the export's file, extracted to a temporary place; write
    /// what is kept into `folder` and say what it is. Nil keeps nothing.
    func preview(of file: URL, item: MediaItem, into folder: URL) async throws -> MediaItem?
}

/// Keeps voice messages as they are, photos and videos only by name. What
/// the package can do alone; the app's previewer adds the previews.
public struct PlainMediaPreviewer: MediaPreviewer {
    public init() {}

    public func preview(of file: URL, item: MediaItem, into folder: URL) async throws -> MediaItem? {
        guard item.kind == .voice else { return item }
        let kept = MediaFiles.safeName(item.name)
        try FileManager.default.copyItem(at: file, to: folder.appendingPathComponent(kept))
        var result = item
        result.file = kept
        return result
    }
}

public enum MediaFiles {
    /// A file name that stays inside the folder it is written to.
    public static func safeName(_ name: String) -> String {
        let cleaned = name.components(separatedBy: CharacterSet(charactersIn: "/\\:")).joined(separator: "_")
        return cleaned.hasPrefix(".") ? "_" + cleaned : (cleaned.isEmpty ? "file" : cleaned)
    }

    /// Whether an export (by its file) has media in it: a .zip with more
    /// than the chat's own text.
    public static func hasMedia(_ url: URL) -> Bool {
        guard url.pathExtension.lowercased() == "zip",
              let archive = try? Archive(url: url, accessMode: .read) else { return false }
        return archive.contains { isMediaEntry($0) }
    }

    static func isMediaEntry(_ entry: Entry) -> Bool {
        guard entry.type == .file, !entry.path.contains("__MACOSX/") else { return false }
        let name = (entry.path as NSString).lastPathComponent
        return !name.hasPrefix(".") && !name.lowercased().hasSuffix(".txt")
    }

    /// Every media file of a .zip export, through `previewer`, into
    /// `folder`. Calls `progress(done, total)` after each.
    static func extract(
        from url: URL,
        into folder: URL,
        previewer: MediaPreviewer,
        progress: (@Sendable (Int, Int) -> Void)?
    ) async throws -> [MediaItem] {
        let archive = try Archive(url: url, accessMode: .read)
        let entries = archive.filter(isMediaEntry)
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let scratch = fileManager.temporaryDirectory.appendingPathComponent("media-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: scratch) }

        var items: [MediaItem] = []
        progress?(0, entries.count)
        for (index, entry) in entries.enumerated() {
            try Task.checkCancellation()
            let name = (entry.path as NSString).lastPathComponent
            let item = MediaItem(name: name, kind: .of(name), originalBytes: Int64(entry.uncompressedSize))
            if item.kind == .other {
                items.append(item)
            } else {
                // One file at a time on disk: an export can be gigabytes.
                let temporary = scratch.appendingPathComponent(MediaFiles.safeName(name))
                do {
                    _ = try archive.extract(entry, to: temporary, skipCRC32: true)
                    items.append(try await previewer.preview(of: temporary, item: item, into: folder) ?? item)
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    // A file that can't be read keeps its name, like a missing one.
                    items.append(item)
                }
                try? fileManager.removeItem(at: temporary)
            }
            progress?(index + 1, entries.count)
        }
        return items
    }

    /// The bytes everything in `folder` takes.
    static func size(of folder: URL) -> Int64 {
        let keys: [URLResourceKey] = [.fileSizeKey, .isRegularFileKey]
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in files {
            guard let values = try? file.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            total += Int64(values.fileSize ?? 0)
        }
        return total
    }
}
