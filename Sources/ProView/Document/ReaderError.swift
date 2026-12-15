import Foundation

/// Errors surfaced to the person through the standard document error sheets.
enum ReaderError: LocalizedError {
    case unreadable
    case protectedDocument
    case writeFailed
    case printingNotAllowed
    case copyingNotAllowed
    case wrongPassword
    case lastPage

    var errorDescription: String? {
        switch self {
        case .unreadable: return "The document could not be opened."
        case .protectedDocument: return "This document is protected."
        case .writeFailed: return "The document could not be written."
        case .printingNotAllowed: return "Printing is not permitted."
        case .copyingNotAllowed: return "Copying content is not permitted."
        case .wrongPassword: return "The password is incorrect."
        case .lastPage: return "A document must contain at least one page."
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .unreadable: return "The file may be damaged or is not a PDF document."
        case .protectedDocument: return "Use Pages ▸ Unlock for Editing and enter the owner password."
        case .printingNotAllowed, .copyingNotAllowed: return "The document’s author has restricted this action."
        default: return nil
        }
    }
}
