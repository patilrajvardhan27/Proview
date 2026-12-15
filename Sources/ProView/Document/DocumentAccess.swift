import PDFKit

/// Central place for every permission decision about an open document.
/// The password is held in memory only, so encryption can be re-applied on save.
struct DocumentAccess {
    /// Whether the file needed a password just to be opened.
    private(set) var requiresPasswordToOpen = false
    private var password: String?

    init(requiresPasswordToOpen: Bool = false) {
        self.requiresPasswordToOpen = requiresPasswordToOpen
    }

    /// Attempts to unlock (or elevate to owner access). Returns false on a wrong password.
    mutating func unlock(_ pdf: PDFDocument, with candidate: String) -> Bool {
        guard pdf.unlock(withPassword: candidate) else { return false }
        if pdf.permissionsStatus == .owner || password == nil {
            password = candidate
        }
        return true
    }

    func isLocked(_ pdf: PDFDocument) -> Bool { pdf.isLocked }

    /// Changes to annotations, pages or the file itself.
    func canModify(_ pdf: PDFDocument) -> Bool {
        guard !pdf.isLocked else { return false }
        guard pdf.isEncrypted else { return true }
        return pdf.permissionsStatus == .owner && password != nil
    }

    func canCopy(_ pdf: PDFDocument) -> Bool { !pdf.isLocked && pdf.allowsCopying }

    func canPrint(_ pdf: PDFDocument) -> Bool { !pdf.isLocked && pdf.allowsPrinting }

    func canSpeak(_ pdf: PDFDocument) -> Bool {
        !pdf.isLocked && (pdf.allowsContentAccessibility || pdf.allowsCopying)
    }

    /// Restricted documents can be elevated with the owner password.
    func canRequestOwnerAccess(_ pdf: PDFDocument) -> Bool {
        pdf.isEncrypted && !pdf.isLocked && !canModify(pdf)
    }

    /// Options that keep an encrypted document encrypted when it is written back.
    func writeOptions(for pdf: PDFDocument) -> [AnyHashable: Any] {
        guard pdf.isEncrypted, let password else { return [:] }
        var options: [AnyHashable: Any] = [PDFDocumentWriteOption.ownerPasswordOption: password]
        if requiresPasswordToOpen {
            options[PDFDocumentWriteOption.userPasswordOption] = password
        }
        return options
    }

    /// Options for an explicitly password-protected export.
    static func encryptionOptions(password: String) -> [AnyHashable: Any] {
        [PDFDocumentWriteOption.userPasswordOption: password,
         PDFDocumentWriteOption.ownerPasswordOption: password]
    }
}
