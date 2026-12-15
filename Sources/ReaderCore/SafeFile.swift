import Foundation

/// Reads files chosen by the person with basic safety limits.
public enum SafeFile {
    public enum ReadError: Error, Equatable, LocalizedError {
        case notARegularFile
        case tooLarge(Int)

        public var errorDescription: String? {
            switch self {
            case .notARegularFile:
                return "The item is not a regular file."
            case .tooLarge(let size):
                let formatted = ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
                return "The file is too large to open safely (\(formatted))."
            }
        }
    }

    /// Returns the file's contents (memory-mapped where safe) if it is a regular
    /// file no larger than `maximumSize` bytes.
    public static func read(_ url: URL, maximumSize: Int) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw ReadError.notARegularFile }
        if let size = values.fileSize, size > maximumSize { throw ReadError.tooLarge(size) }
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        guard data.count <= maximumSize else { throw ReadError.tooLarge(data.count) }
        return data
    }
}
