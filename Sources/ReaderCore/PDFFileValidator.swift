import Foundation

/// Performs cheap structural checks before a file is handed to the PDF parser.
public enum PDFFileValidator {
    /// Files larger than this are refused to bound memory use.
    public static let maximumFileSize: Int = 2 * 1024 * 1024 * 1024
    /// The PDF specification allows the header to appear within the first 1024 bytes.
    static let headerSearchWindow = 1024
    static let signature = Array("%PDF-".utf8)

    public enum ValidationError: Error, Equatable, LocalizedError {
        case tooLarge(Int)
        case missingHeader

        public var errorDescription: String? {
            switch self {
            case .tooLarge(let size):
                let formatted = ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
                return "The file is too large to open safely (\(formatted))."
            case .missingHeader:
                return "The file is not a valid PDF document."
            }
        }
    }

    /// Validates the file at `url` and returns its contents (memory-mapped where safe).
    public static func loadData(from url: URL) throws -> Data {
        let data = try SafeFile.read(url, maximumSize: maximumFileSize)
        try validate(data)
        return data
    }

    /// Throws unless `data` is within the size limit and carries a PDF header.
    public static func validate(_ data: Data) throws {
        guard data.count <= maximumFileSize else { throw ValidationError.tooLarge(data.count) }
        guard hasHeader(data) else { throw ValidationError.missingHeader }
    }

    static func hasHeader(_ data: Data) -> Bool {
        let window = data.prefix(headerSearchWindow + signature.count)
        guard window.count >= signature.count else { return false }
        let bytes = [UInt8](window)
        for start in 0...(bytes.count - signature.count)
        where bytes[start..<(start + signature.count)].elementsEqual(signature) {
            return true
        }
        return false
    }
}
