import Foundation
import ZIPFoundation

/// Reads the chat out of whatever WhatsApp's "Export chat" handed over: a
/// `.zip` (iOS always, Android with media) or a bare `.txt`.
///
/// Mirrors `Parser.readFile` on the web: only the chat's own entry is
/// extracted, because an export with media can be gigabytes.
public enum ChatArchive {
    public enum Failure: Error, Equatable {
        case unsupportedFile
        case noChatInArchive
        case unreadableText
    }

    public static func readText(from url: URL) throws -> String {
        if url.pathExtension.lowercased() == "zip" {
            return try readZip(url)
        }
        guard url.pathExtension.lowercased() == "txt" || url.pathExtension.isEmpty else {
            throw Failure.unsupportedFile
        }
        return try decode(Data(contentsOf: url))
    }

    private static func readZip(_ url: URL) throws -> String {
        let archive = try Archive(url: url, accessMode: .read)
        // iOS names the chat _chat.txt. Any other .txt can be an attachment,
        // even another chat's export sent in this one.
        let entry = archive["_chat.txt"]
            ?? archive.first { $0.type == .file && $0.path.hasSuffix(".txt") && !$0.path.contains("__MACOSX/") }
        guard let entry else { throw Failure.noChatInArchive }
        var data = Data()
        _ = try archive.extract(entry, skipCRC32: true) { data.append($0) }
        return try decode(data)
    }

    private static func decode(_ data: Data) throws -> String {
        if let text = String(data: data, encoding: .utf8) { return text }
        if let text = String(data: data, encoding: .utf16) { return text }
        if let text = String(data: data, encoding: .isoLatin1) { return text }
        throw Failure.unreadableText
    }
}
