import AVFoundation
import ChatKit
import Foundation
import Speech

/// Writes out voice messages with Apple's on-device speech recognition:
/// nothing is uploaded. The language's model is downloaded by the system the
/// first time it is used.
enum VoiceTranscriber {
    enum Failure: Error { case unsupportedLanguage, unreadableAudio }

    /// The languages offered, by name; empty where the iPhone can't do it.
    static func languages() async -> [Locale] {
        guard SpeechTranscriber.isAvailable else { return [] }
        return await SpeechTranscriber.supportedLocales
    }

    /// The offered language closest to the app's.
    static func usualLanguage() async -> Locale? {
        await SpeechTranscriber.supportedLocale(equivalentTo: .current)
    }

    /// Downloads the language's model, if it isn't here yet.
    static func prepare(_ locale: Locale) async throws {
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
    }

    /// What is said in one file; "" when nothing is.
    static func transcribe(_ url: URL, locale: Locale) async throws -> String {
        let transcriber = SpeechTranscriber(locale: locale, preset: .transcription)
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
            throw Failure.unsupportedLanguage
        }
        let pcm = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: pcm) }
        try decode(url, to: pcm, as: format)

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        async let text = transcriber.results.reduce(into: "") { $0 += String($1.text.characters) }
        if let end = try await analyzer.analyzeSequence(from: AVAudioFile(forReading: pcm)) {
            try await analyzer.finalizeAndFinish(through: end)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The voice message as plain audio in the format speech recognition
    /// takes. WhatsApp's are Opus in Ogg (`OggOpus`); other apps' (m4a, mp3)
    /// are opened as they are.
    static func decode(_ url: URL, to output: URL, as format: AVAudioFormat) throws {
        let source: Source
        if let voice = try? OggOpus(Data(contentsOf: url)) {
            source = try OpusSource(voice)
        } else {
            source = try FileSource(AVAudioFile(forReading: url))
        }
        guard let converter = AVAudioConverter(from: source.format, to: format) else { throw Failure.unreadableAudio }
        let file = try AVAudioFile(
            forWriting: output, settings: format.settings,
            commonFormat: format.commonFormat, interleaved: format.isInterleaved
        )
        while true {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192) else { throw Failure.unreadableAudio }
            var error: NSError?
            let status = converter.convert(to: buffer, error: &error) { _, status in
                let next = source.next()
                status.pointee = next == nil ? .endOfStream : .haveData
                return next
            }
            if let error { throw error }
            if buffer.frameLength > 0 { try file.write(from: buffer) }
            if status == .endOfStream || status == .error || buffer.frameLength == 0 { break }
        }
    }

    /// Audio handed to the converter piece by piece. Only ever used by the
    /// one conversion that made it, on its thread.
    private class Source: @unchecked Sendable {
        let format: AVAudioFormat
        init(format: AVAudioFormat) { self.format = format }
        func next() -> AVAudioBuffer? { nil }
    }

    private final class FileSource: Source, @unchecked Sendable {
        private let file: AVAudioFile
        init(_ file: AVAudioFile) throws {
            self.file = file
            super.init(format: file.processingFormat)
        }
        override func next() -> AVAudioBuffer? {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192),
                  (try? file.read(into: buffer)) != nil, buffer.frameLength > 0 else { return nil }
            return buffer
        }
    }

    private final class OpusSource: Source, @unchecked Sendable {
        private var packets: ArraySlice<Data>
        init(_ voice: OggOpus) throws {
            guard let first = voice.packets.first else { throw Failure.unreadableAudio }
            var description = AudioStreamBasicDescription(
                mSampleRate: 48_000, mFormatID: kAudioFormatOpus, mFormatFlags: 0, mBytesPerPacket: 0,
                mFramesPerPacket: UInt32(OggOpus.samples(in: first)), mBytesPerFrame: 0,
                mChannelsPerFrame: UInt32(voice.channels), mBitsPerChannel: 0, mReserved: 0
            )
            guard let format = AVAudioFormat(streamDescription: &description) else { throw Failure.unreadableAudio }
            packets = voice.packets[...]
            super.init(format: format)
        }
        override func next() -> AVAudioBuffer? {
            guard let packet = packets.popFirst() else { return nil }
            let buffer = AVAudioCompressedBuffer(format: format, packetCapacity: 1, maximumPacketSize: packet.count)
            packet.copyBytes(to: buffer.data.assumingMemoryBound(to: UInt8.self), count: packet.count)
            buffer.byteLength = UInt32(packet.count)
            buffer.packetCount = 1
            buffer.packetDescriptions?.pointee = AudioStreamPacketDescription(
                mStartOffset: 0, mVariableFramesInPacket: 0, mDataByteSize: UInt32(packet.count)
            )
            return buffer
        }
    }
}
