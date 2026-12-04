import AVFoundation
import ChatKit
import SwiftUI

/// Writes the chat video as an H.264 MP4: each scene is rendered once, as a
/// still, and held on screen for `holdSeconds`. Everything runs on the device.
@MainActor
enum ChatVideoExporter {
    static let holdSeconds = 4.0
    static let pixelWidth = 1080
    static let pixelHeight = 1920

    enum ExportError: LocalizedError {
        case render
        case writer(String)

        var errorDescription: String? {
            switch self {
            case .render: String(localized: "A frame could not be drawn.")
            case .writer(let reason): reason
            }
        }
    }

    /// `progress` is told the number of scenes written so far.
    static func export(_ scenes: [ChatVideoScene], to url: URL, progress: (Int) -> Void) async throws {
        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: pixelWidth,
            AVVideoHeightKey: pixelHeight,
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        guard writer.startWriting() else {
            throw ExportError.writer(writer.error?.localizedDescription ?? String(localized: "The video could not start."))
        }
        writer.startSession(atSourceTime: .zero)

        var time = CMTime.zero
        let hold = CMTime(seconds: holdSeconds, preferredTimescale: 600)
        for (done, scene) in scenes.enumerated() {
            let buffer = try pixelBuffer(for: scene)
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(10))
            }
            guard adaptor.append(buffer, withPresentationTime: time) else {
                throw ExportError.writer(writer.error?.localizedDescription ?? String(localized: "A frame could not be written."))
            }
            time = time + hold
            progress(done + 1)
        }

        // The last scene stays until the end of its hold.
        writer.endSession(atSourceTime: time)
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw ExportError.writer(writer.error?.localizedDescription ?? String(localized: "The video could not be finished."))
        }
    }

    private static func pixelBuffer(for scene: ChatVideoScene) throws -> CVPixelBuffer {
        let renderer = ImageRenderer(content: scene)
        renderer.scale = CGFloat(pixelWidth) / ChatVideoScene.size.width
        guard let image = renderer.cgImage else { throw ExportError.render }

        var buffer: CVPixelBuffer?
        let attributes = [kCVPixelBufferCGImageCompatibilityKey as String: true,
                          kCVPixelBufferCGBitmapContextCompatibilityKey as String: true] as CFDictionary
        guard CVPixelBufferCreate(nil, pixelWidth, pixelHeight, kCVPixelFormatType_32ARGB, attributes, &buffer) == kCVReturnSuccess,
              let buffer else { throw ExportError.render }

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else { throw ExportError.render }
        context.draw(image, in: CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        return buffer
    }
}
