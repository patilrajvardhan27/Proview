import Foundation
import ReaderCore

enum FormatChecks {
    static func run(_ r: CheckRunner) {
        let zip = Data([0x50, 0x4B, 0x03, 0x04, 0x14, 0x00])
        let ole = Data([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, 0x00])
        let rtf = Data("{\\rtf1\\ansi hello}".utf8)
        let html = Data("<html><img src='https://x'></html>".utf8)

        r.expect(ConvertibleFormat.docx.hasValidSignature(zip), "docx zip accepted")
        r.expect(ConvertibleFormat.odt.hasValidSignature(zip), "odt zip accepted")
        r.expect(ConvertibleFormat.doc.hasValidSignature(ole), "doc OLE accepted")
        r.expect(ConvertibleFormat.rtf.hasValidSignature(rtf), "rtf accepted")
        r.expect(!ConvertibleFormat.docx.hasValidSignature(html), "HTML renamed .docx rejected")
        r.expect(!ConvertibleFormat.doc.hasValidSignature(rtf), "RTF renamed .doc rejected")
        r.expect(!ConvertibleFormat.rtf.hasValidSignature(Data()), "empty rejected")
        r.expect(!ConvertibleFormat.docx.hasValidSignature(Data([0x50, 0x4B])), "truncated rejected")

        r.expectEqual(ConvertibleFormat.format(forExtension: "DOCX"), .docx, "extension lookup")
        r.expectEqual(ConvertibleFormat.format(forExtension: "pdf"), nil, "pdf is not convertible")
        r.expectEqual(ConvertibleFormat.format(forTypeIdentifier: "public.rtf"), .rtf, "type lookup")
        r.expectEqual(Set(ConvertibleFormat.allCases.map(\.typeIdentifier)).count, 4, "distinct type identifiers")
    }
}
