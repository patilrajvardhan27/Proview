import Compression
import Foundation

/// Reads entries from a ZIP archive held in memory, such as a .docx package.
///
/// Only what Office files use is supported: stored and deflated entries, no
/// encryption, no ZIP64. Sizes come from the central directory and are checked
/// before anything is allocated, so a crafted archive cannot make the reader
/// inflate more than `maximumEntrySize` bytes for one entry.
public struct ZipArchive: Sendable {
    public enum ZipError: Error, Equatable {
        case malformed
        case unsupported
        case tooLarge
        case missingEntry
    }

    struct Entry: Sendable {
        let method: UInt16
        let flags: UInt16
        let compressedSize: Int
        let uncompressedSize: Int
        let localHeaderOffset: Int
    }

    public static let maximumEntrySize = 64 * 1024 * 1024
    static let maximumEntryCount = 20_000

    private let data: Data
    private let entries: [String: Entry]

    /// Entry names, as stored in the archive.
    public var names: [String] { Array(entries.keys) }

    public init(data: Data) throws {
        self.data = data
        let end = try Self.endOfCentralDirectory(in: data)
        guard let count = data.u16(at: end + 10), let directorySize = data.u32(at: end + 12),
              let directoryOffset = data.u32(at: end + 16) else { throw ZipError.malformed }
        // 0xFFFF / 0xFFFFFFFF mean the real values are in a ZIP64 record.
        guard count != 0xFFFF, directoryOffset != 0xFFFF_FFFF else { throw ZipError.unsupported }
        guard Int(count) <= Self.maximumEntryCount else { throw ZipError.tooLarge }
        guard Int(directoryOffset) + Int(directorySize) <= end else { throw ZipError.malformed }

        var entries: [String: Entry] = [:]
        var cursor = Int(directoryOffset)
        for _ in 0..<Int(count) {
            guard data.u32(at: cursor) == 0x0201_4B50,
                  let flags = data.u16(at: cursor + 8), let method = data.u16(at: cursor + 10),
                  let compressed = data.u32(at: cursor + 20), let uncompressed = data.u32(at: cursor + 24),
                  let nameLength = data.u16(at: cursor + 28), let extraLength = data.u16(at: cursor + 30),
                  let commentLength = data.u16(at: cursor + 32), let offset = data.u32(at: cursor + 42),
                  let nameBytes = data.bytes(at: cursor + 46, count: Int(nameLength)) else {
                throw ZipError.malformed
            }
            let name = String(bytes: nameBytes, encoding: .utf8) ?? String(decoding: nameBytes, as: UTF8.self)
            let key = Self.normalized(name)
            if entries[key] == nil {
                entries[key] = Entry(method: method, flags: flags, compressedSize: Int(compressed),
                                     uncompressedSize: Int(uncompressed), localHeaderOffset: Int(offset))
            }
            cursor += 46 + Int(nameLength) + Int(extraLength) + Int(commentLength)
        }
        self.entries = entries
    }

    public func contains(_ name: String) -> Bool { entries[Self.normalized(name)] != nil }

    /// The uncompressed size the archive declares for an entry.
    public func declaredSize(of name: String) -> Int? { entries[Self.normalized(name)]?.uncompressedSize }

    /// Inflates one entry. Throws `tooLarge` when it declares more than `maximumSize` bytes.
    public func contents(of name: String, maximumSize: Int = maximumEntrySize) throws -> Data {
        guard let entry = entries[Self.normalized(name)] else { throw ZipError.missingEntry }
        guard entry.flags & 0x1 == 0, entry.compressedSize != 0xFFFF_FFFF,
              entry.uncompressedSize != 0xFFFF_FFFF, entry.localHeaderOffset != 0xFFFF_FFFF else {
            throw ZipError.unsupported
        }
        guard entry.uncompressedSize <= min(maximumSize, Self.maximumEntrySize) else { throw ZipError.tooLarge }
        let header = entry.localHeaderOffset
        guard data.u32(at: header) == 0x0403_4B50,
              let nameLength = data.u16(at: header + 26), let extraLength = data.u16(at: header + 28),
              let payload = data.bytes(at: header + 30 + Int(nameLength) + Int(extraLength),
                                       count: entry.compressedSize) else {
            throw ZipError.malformed
        }
        switch entry.method {
        case 0:
            guard entry.compressedSize == entry.uncompressedSize else { throw ZipError.malformed }
            return Data(payload)
        case 8:
            return try Self.inflate(payload, expectedSize: entry.uncompressedSize)
        default:
            throw ZipError.unsupported
        }
    }

    // MARK: Helpers

    static func normalized(_ name: String) -> String {
        var path = name.replacingOccurrences(of: "\\", with: "/")
        while path.hasPrefix("/") { path.removeFirst() }
        return path.lowercased()
    }

    private static func endOfCentralDirectory(in data: Data) throws -> Int {
        guard data.count >= 22 else { throw ZipError.malformed }
        // The record is 22 bytes plus a comment of at most 65,535 bytes, at the very end.
        let lowest = max(0, data.count - 22 - 0xFFFF)
        var position = data.count - 22
        while position >= lowest {
            if data.u32(at: position) == 0x0605_4B50 { return position }
            position -= 1
        }
        throw ZipError.malformed
    }

    /// Raw DEFLATE (RFC 1951), which is what Apple's `COMPRESSION_ZLIB` decodes.
    private static func inflate(_ source: Data.SubSequence, expectedSize: Int) throws -> Data {
        guard expectedSize > 0 else { return Data() }
        guard !source.isEmpty else { throw ZipError.malformed }
        var output = Data(count: expectedSize)
        let written = output.withUnsafeMutableBytes { destination in
            source.withUnsafeBytes { input in
                compression_decode_buffer(destination.bindMemory(to: UInt8.self).baseAddress!, expectedSize,
                                          input.bindMemory(to: UInt8.self).baseAddress!, input.count,
                                          nil, COMPRESSION_ZLIB)
            }
        }
        guard written == expectedSize else { throw ZipError.malformed }
        return output
    }
}

private extension Data {
    func u16(at offset: Int) -> UInt16? {
        guard offset >= 0, offset + 2 <= count else { return nil }
        return withUnsafeBytes { UInt16(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt16.self)) }
    }

    func u32(at offset: Int) -> UInt32? {
        guard offset >= 0, offset + 4 <= count else { return nil }
        return withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self)) }
    }

    /// A bounds-checked slice, `count` bytes from `offset` (relative to the start).
    func bytes(at offset: Int, count length: Int) -> Data.SubSequence? {
        guard offset >= 0, length >= 0, offset + length <= count else { return nil }
        return self[(startIndex + offset)..<(startIndex + offset + length)]
    }
}
