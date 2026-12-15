import Foundation
import ReaderCore

enum ValidatorChecks {
    static func run(_ r: CheckRunner) {
        r.expect((try? PDFFileValidator.validate(Data("%PDF-1.7\n".utf8))) != nil, "plain header accepted")
        let padded = Data(repeating: 0x20, count: 500) + Data("%PDF-1.4".utf8)
        r.expect((try? PDFFileValidator.validate(padded)) != nil, "header within 1024 bytes accepted")
        let late = Data(repeating: 0x20, count: 2000) + Data("%PDF-1.4".utf8)
        r.expectThrows(PDFFileValidator.ValidationError.missingHeader, "header too late") {
            try PDFFileValidator.validate(late)
        }
        r.expectThrows(PDFFileValidator.ValidationError.missingHeader, "empty data") {
            try PDFFileValidator.validate(Data())
        }
        r.expectThrows(PDFFileValidator.ValidationError.missingHeader, "HTML disguised as PDF") {
            try PDFFileValidator.validate(Data("<html>%PD".utf8))
        }
        checkFileLoading(r)
    }

    private static func checkFileLoading(_ r: CheckRunner) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("reader-checks-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let file = directory.appendingPathComponent("a.pdf")
            try Data("%PDF-1.7".utf8).write(to: file)
            r.expect((try? PDFFileValidator.loadData(from: file)) != nil, "valid file loads")
            r.expectThrows(SafeFile.ReadError.notARegularFile, "directory refused") {
                _ = try PDFFileValidator.loadData(from: directory)
            }
        } catch {
            r.expect(false, "temporary file setup failed: \(error)")
        }
    }
}
