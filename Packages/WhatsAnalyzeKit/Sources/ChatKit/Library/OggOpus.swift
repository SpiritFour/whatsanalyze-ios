import Foundation

/// The Opus packets of a WhatsApp voice message (.opus: an Ogg file).
/// Apple's frameworks decode Opus, but don't dependably open its Ogg
/// container, so it is taken apart here (RFC 3533, RFC 7845).
public struct OggOpus: Sendable {
    public enum Failure: Error { case notOggOpus }

    public let channels: Int
    /// Samples at 48 kHz to drop from the start.
    public let preSkip: Int
    public let packets: [Data]

    public init(_ file: Data) throws {
        let bytes = [UInt8](file)
        var packets: [Data] = []
        var partial = Data()
        var position = 0
        while position + 27 <= bytes.count, bytes[position..<position + 4].elementsEqual("OggS".utf8) {
            let segments = Int(bytes[position + 26])
            var body = position + 27 + segments
            guard body <= bytes.count else { break }
            // A packet is cut into 255-byte pieces; a shorter one ends it,
            // and it can go on in the next page.
            for length in bytes[position + 27..<body] {
                // Cut off mid-download: keep what is whole.
                guard body + Int(length) <= bytes.count else { break }
                partial.append(contentsOf: bytes[body..<body + Int(length)])
                body += Int(length)
                if length < 255 {
                    packets.append(partial)
                    partial = Data()
                }
            }
            position = body
        }
        guard packets.count > 2, packets[0].count >= 19, packets[0].starts(with: "OpusHead".utf8) else { throw Failure.notOggOpus }
        let head = [UInt8](packets[0])
        channels = Int(head[9])
        preSkip = Int(head[10]) | Int(head[11]) << 8
        // The second packet is the file's tags.
        self.packets = packets.dropFirst(2).filter { !$0.isEmpty }
    }

    /// Samples (48 kHz) one packet decodes to, from its first bytes (RFC 6716, 3.1).
    public static func samples(in packet: Data) -> Int {
        let bytes = [UInt8](packet.prefix(2))
        guard let toc = bytes.first else { return 0 }
        let config = Int(toc >> 3)
        let frame = switch config {
        case 0..<12: [480, 960, 1920, 2880][config % 4]
        case 12..<16: [480, 960][config % 2]
        default: [120, 240, 480, 960][config % 4]
        }
        let count = switch toc & 3 {
        case 0: 1
        case 3: bytes.count > 1 ? Int(bytes[1] & 63) : 0
        default: 2
        }
        return frame * count
    }
}
