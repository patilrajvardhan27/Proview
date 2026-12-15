import Foundation
import ReaderCore

enum WordPictureChecks {
    static func run(_ r: CheckRunner) {
        zip(r)
        parsing(r)
        alignment(r)
    }

    // MARK: ZIP

    /// Builds a ZIP of stored (uncompressed) entries.
    static func storedZip(_ files: [(String, Data)]) -> Data {
        enum Field { case u16(Int), u32(Int), bytes(Data) }
        func encode(_ fields: [Field]) -> Data {
            var data = Data()
            for field in fields {
                switch field {
                case .u16(let v): withUnsafeBytes(of: UInt16(v).littleEndian) { data.append(contentsOf: $0) }
                case .u32(let v): withUnsafeBytes(of: UInt32(v).littleEndian) { data.append(contentsOf: $0) }
                case .bytes(let d): data.append(d)
                }
            }
            return data
        }
        var out = Data(), central = Data()
        for (name, body) in files {
            let offset = out.count
            let nameData = Data(name.utf8)
            out.append(encode([.u32(0x04034B50), .u16(20), .u16(0), .u16(0), .u16(0), .u16(0), .u32(0),
                               .u32(body.count), .u32(body.count), .u16(nameData.count), .u16(0),
                               .bytes(nameData), .bytes(body)]))
            central.append(encode([.u32(0x02014B50), .u16(20), .u16(20), .u16(0), .u16(0), .u16(0), .u16(0),
                                   .u32(0), .u32(body.count), .u32(body.count), .u16(nameData.count), .u16(0),
                                   .u16(0), .u16(0), .u16(0), .u32(0), .u32(offset), .bytes(nameData)]))
        }
        let start = out.count
        out.append(central)
        out.append(encode([.u32(0x06054B50), .u16(0), .u16(0), .u16(files.count), .u16(files.count),
                           .u32(central.count), .u32(start), .u16(0)]))
        return out
    }

    static func zip(_ r: CheckRunner) {
        let archive = try? ZipArchive(data: storedZip([("word/document.xml", Data("<x/>".utf8)),
                                                       ("Word/Media/Image1.PNG", Data([1, 2, 3]))]))
        r.expect(archive != nil, "stored zip opens")
        r.expectEqual(try? archive?.contents(of: "word/document.xml"), Data("<x/>".utf8), "entry read")
        r.expectEqual(try? archive?.contents(of: "word/media/image1.png"), Data([1, 2, 3]), "names match case-insensitively")
        r.expectEqual(archive?.declaredSize(of: "/word/media/image1.png"), 3, "leading slash ignored")
        r.expectThrows(ZipArchive.ZipError.missingEntry, "missing entry") {
            _ = try archive?.contents(of: "word/nothing.xml")
        }
        r.expectThrows(ZipArchive.ZipError.tooLarge, "per-call size limit") {
            _ = try archive?.contents(of: "word/document.xml", maximumSize: 2)
        }
        r.expectThrows(ZipArchive.ZipError.malformed, "garbage rejected") {
            _ = try ZipArchive(data: Data(repeating: 0x41, count: 100))
        }
        r.expectThrows(ZipArchive.ZipError.malformed, "empty rejected") { _ = try ZipArchive(data: Data()) }
        let full = storedZip([("a.txt", Data("hello".utf8))])
        var truncated = full
        truncated.removeSubrange(10..<20) // breaks the local header, central directory intact
        let broken = try? ZipArchive(data: truncated)
        r.expect((try? broken?.contents(of: "a.txt")) == nil, "corrupt entry not returned")
    }

    // MARK: document.xml

    static let ns = """
        xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" \
        xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" \
        xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" \
        xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" \
        xmlns:v="urn:schemas-microsoft-com:vml" \
        xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006"
        """

    static func drawing(_ id: String, rot: Int = 0, crop: String = "") -> String {
        """
        <w:drawing><wp:inline><wp:extent cx="2540000" cy="1270000"/><a:graphic><a:graphicData>\
        <a:blipFill><a:blip r:embed="\(id)"/>\(crop)</a:blipFill>\
        <a:xfrm rot="\(rot)" flipH="1"/></a:graphicData></a:graphic></wp:inline></w:drawing>
        """
    }

    static func parsing(_ r: CheckRunner) {
        let rels = WordPictureReader.parseRelationships(Data("""
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
            <Relationship Id="rId4" Type="…/image" Target="media/image1.png"/>
            <Relationship Id="rId5" Type="…/image" Target="../word/media/Two.JPG"/>
            <Relationship Id="rId6" Type="…/image" Target="https://example.com/x.png" TargetMode="External"/>
            </Relationships>
            """.utf8), baseDirectory: "word")
        r.expectEqual(rels["rId4"], "word/media/image1.png", "relative target")
        r.expectEqual(rels["rId5"], "word/media/two.jpg", "parent-relative target")
        r.expect(rels["rId6"] == nil, "external image never followed")

        let xml = """
            <w:document \(ns)><w:body>
            <w:p><w:r><w:t>Intro</w:t></w:r></w:p>
            <w:p><w:pPr><w:tabs><w:tab w:val="left"/></w:tabs></w:pPr>\
            <w:r><w:t>ab</w:t><w:tab/></w:r><w:r>\(drawing("rId4", rot: -5_400_000, crop: "<a:srcRect l=\"10000\" b=\"20000\"/>"))</w:r></w:p>
            <w:p><w:r><mc:AlternateContent><mc:Choice>\(drawing("rId5"))</mc:Choice>\
            <mc:Fallback><w:pict><v:imagedata r:id="rId4"/></w:pict></mc:Fallback></mc:AlternateContent></w:r>\
            <w:r><w:txbxContent><w:p><w:r><w:t>boxed</w:t></w:r></w:p></w:txbxContent></w:r></w:p>
            <w:p><w:r><w:pict><v:shape style="width:72pt;height:1in"><v:imagedata r:id="rId4"/></v:shape></w:pict></w:r></w:p>
            <w:p><w:r>\(drawing("rId6"))</w:r></w:p>
            </w:body></w:document>
            """
        let body = WordPictureReader.parseDocument(Data(xml.utf8), relationships: rels)
        r.expectEqual(body.paragraphs.count, 5, "text box paragraphs are not body paragraphs")
        r.expectEqual(body.paragraphs.first, "Intro", "paragraph text")
        r.expectEqual(body.pictures.count, 3, "fallback copy and external picture skipped")
        let first = body.pictures.first
        r.expectEqual(first?.paragraphIndex, 1, "picture paragraph")
        r.expectEqual(first?.offset, 3, "offset counts text and run tabs, not tab stops")
        r.expectEqual(first?.width, 200, "EMU width to points")
        r.expectEqual(first?.height, 100, "EMU height to points")
        r.expectEqual(first?.rotation, -90, "rotation in degrees")
        r.expectEqual(first?.flipsHorizontally, true, "flip")
        r.expectEqual(first?.cropLeft, 0.1, "left crop")
        r.expectEqual(first?.cropBottom, 0.2, "bottom crop")
        r.expectEqual(body.pictures.dropFirst().first?.mediaPath, "word/media/two.jpg", "compatibility choice used")
        let vml = body.pictures.last
        r.expectEqual(vml?.paragraphIndex, 3, "VML picture paragraph")
        r.expectEqual(vml?.width, 72, "VML width in points")
        r.expectEqual(vml?.height, 72, "VML inches to points")

        let hostile = Data("<!DOCTYPE x [<!ENTITY e SYSTEM \"file:///etc/passwd\">]><w:document \(ns)><w:body><w:p><w:r><w:t>&e;</w:t></w:r></w:p></w:body></w:document>".utf8)
        let parsed = WordPictureReader.parseDocument(hostile, relationships: [:])
        r.expect(!(parsed.paragraphs.first ?? "").contains("root"), "external entities not resolved")
    }

    // MARK: Alignment

    static func alignment(_ r: CheckRunner) {
        r.expectEqual(WordPictureReader.align(["a", "", "b"], to: ["x", "y", "z"]), [0, 1, 2], "equal counts map one to one")
        // A dropped paragraph ("gone") must not shift what follows.
        let mapped = WordPictureReader.align(["Title", "gone", "", "Body text"], to: ["Title", "", "Body text"])
        r.expectEqual(mapped[0], 0, "anchor by text")
        r.expectEqual(mapped[3], 2, "realigns on the next matching text")
        r.expectEqual(WordPictureReader.align(["a", "b"], to: []), [nil, nil], "nothing imported")
    }
}
