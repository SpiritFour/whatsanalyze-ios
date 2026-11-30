import AVFoundation
import ChatKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The small files the library keeps of an export's media:
/// - photos: at most 1280 px on the long side (sharp in a printed PDF), in
///   their own format, JPEG for HEIC;
/// - videos: a poster frame of the same size, and the length;
/// - voice messages: as they are (Opus, a few kB a second).
/// Everything else is kept by name only.
struct MediaPreviews: MediaPreviewer {
    static let maxPixels = 1280
    static let quality = 0.72

    func preview(of file: URL, item: MediaItem, into folder: URL) async throws -> MediaItem? {
        switch item.kind {
        case .photo: return try photo(file, item, folder)
        case .video: return try await video(file, item, folder)
        case .voice: return try await voice(file, item, folder)
        case .other: return item
        }
    }

    private func photo(_ file: URL, _ item: MediaItem, _ folder: URL) throws -> MediaItem {
        // Decoded straight at the small size: a 12 MP photo never sits in memory whole.
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: Self.maxPixels,
                  kCGImageSourceShouldCacheImmediately: true,
              ] as CFDictionary) else { return item }
        let png = item.name.lowercased().hasSuffix(".png")
        let jpeg = ["jpg", "jpeg"].contains((item.name as NSString).pathExtension.lowercased())
        // The PDF code decides the format by the name, so the name says it.
        let name = MediaFiles.safeName(item.name) + (png || jpeg ? "" : ".jpg")
        try write(image, to: folder.appendingPathComponent(name), type: png ? .png : .jpeg)
        var result = item
        result.file = name
        result.width = image.width
        result.height = image.height
        return result
    }

    private func video(_ file: URL, _ item: MediaItem, _ folder: URL) async throws -> MediaItem {
        let asset = AVURLAsset(url: file)
        var result = item
        let duration = try? await asset.load(.duration).seconds
        if let duration, duration.isFinite { result.duration = duration }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: Self.maxPixels, height: Self.maxPixels)
        // A moment in, past a black first frame; the start of a very short clip.
        let at = CMTime(seconds: min(1, (result.duration ?? 0) / 2), preferredTimescale: 600)
        guard let (image, _) = try? await generator.image(at: at) else { return result }
        let name = MediaFiles.safeName(item.name) + ".jpg"
        try write(image, to: folder.appendingPathComponent(name), type: .jpeg)
        result.file = name
        result.width = image.width
        result.height = image.height
        return result
    }

    private func voice(_ file: URL, _ item: MediaItem, _ folder: URL) async throws -> MediaItem {
        var result = try await PlainMediaPreviewer().preview(of: file, item: item, into: folder) ?? item
        // Opus is not something AVFoundation reads; the PDF code measures it
        // itself. The length of the others where AVFoundation can tell.
        if let duration = try? await AVURLAsset(url: file).load(.duration).seconds, duration.isFinite, duration > 0 {
            result.duration = duration
        }
        return result
    }

    private func write(_ image: CGImage, to url: URL, type: UTType) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: Self.quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}
