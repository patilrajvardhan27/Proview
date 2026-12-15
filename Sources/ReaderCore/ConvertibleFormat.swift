import Foundation

/// Word-processing formats that can be opened by converting them to PDF.
public enum ConvertibleFormat: String, CaseIterable, Sendable {
    case docx, doc, odt, rtf

    /// Word files are parsed by the system text importer, so keep inputs modest.
    public static let maximumFileSize = 100 * 1024 * 1024

    public var typeIdentifier: String {
        switch self {
        case .docx: return "org.openxmlformats.wordprocessingml.document"
        case .doc: return "com.microsoft.word.doc"
        case .odt: return "org.oasis-open.opendocument.text"
        case .rtf: return "public.rtf"
        }
    }

    public var displayName: String {
        switch self {
        case .docx: return "Word Document"
        case .doc: return "Word 97–2004 Document"
        case .odt: return "OpenDocument Text"
        case .rtf: return "Rich Text Document"
        }
    }

    public static func format(forTypeIdentifier identifier: String) -> ConvertibleFormat? {
        allCases.first { $0.typeIdentifier == identifier }
    }

    public static func format(forExtension fileExtension: String) -> ConvertibleFormat? {
        ConvertibleFormat(rawValue: fileExtension.lowercased())
    }

    /// Checks the file's leading bytes so content cannot masquerade as another
    /// format (for example HTML renamed to .docx, which would load a web engine).
    public func hasValidSignature(_ data: Data) -> Bool {
        let bytes = [UInt8](data.prefix(8))
        switch self {
        case .docx, .odt:
            return bytes.starts(with: [0x50, 0x4B, 0x03, 0x04])
        case .doc:
            return bytes.starts(with: [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1])
        case .rtf:
            return bytes.starts(with: Array("{\\rtf".utf8))
        }
    }

    public enum ContentError: Error, Equatable, LocalizedError {
        case signatureMismatch(String)

        public var errorDescription: String? {
            switch self {
            case .signatureMismatch(let name): return "The file is not a valid \(name)."
            }
        }
    }

    /// Reads and validates a file of this format.
    public func loadData(from url: URL) throws -> Data {
        let data = try SafeFile.read(url, maximumSize: Self.maximumFileSize)
        guard hasValidSignature(data) else { throw ContentError.signatureMismatch(displayName) }
        return data
    }
}
