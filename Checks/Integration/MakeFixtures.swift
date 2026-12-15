// Generates test files: PDFs (sample with outline + links, locked, owner-restricted, fake)
// and word-processing documents (docx, doc, odt, rtf, a long docx, HTML disguised as docx).
import AppKit
import PDFKit

let out = CommandLine.arguments[1]
let data = NSMutableData()
var box = CGRect(x: 0, y: 0, width: 612, height: 792)
let consumer = CGDataConsumer(data: data as CFMutableData)!
let ctx = CGContext(consumer: consumer, mediaBox: &box, nil)!
for i in 1...12 {
    ctx.beginPDFPage(nil)
    let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.current = ns
    let text = "Chapter \(i)\n\nThe quick brown fox jumps over the lazy dog. Searchable keyword alpha on page \(i).\nVisit https://example.com for more.\n" + String(repeating: "Lorem ipsum dolor sit amet. ", count: 30)
    (text as NSString).draw(in: CGRect(x: 60, y: 100, width: 490, height: 640), withAttributes: [.font: NSFont.systemFont(ofSize: 14)])
    ctx.endPDFPage()
}
ctx.closePDF()
let doc = PDFDocument(data: data as Data)!
let root = PDFOutline()
for i in 0..<doc.pageCount {
    let o = PDFOutline(); o.label = "Chapter \(i+1)"
    o.destination = PDFDestination(page: doc.page(at: i)!, at: CGPoint(x: 0, y: 792))
    root.insertChild(o, at: i)
}
doc.outlineRoot = root
let p0 = doc.page(at: 0)!
for (i, s) in ["https://example.com", "file:///etc/hosts"].enumerated() {
    let a = PDFAnnotation(bounds: CGRect(x: 60, y: 40 + CGFloat(i)*30, width: 200, height: 20), forType: .link, withProperties: nil)
    a.url = URL(string: s)
    p0.addAnnotation(a)
}
doc.write(to: URL(fileURLWithPath: out + "/sample.pdf"))
doc.write(to: URL(fileURLWithPath: out + "/locked.pdf"), withOptions: [.userPasswordOption: "secret", .ownerPasswordOption: "secret"])
doc.write(to: URL(fileURLWithPath: out + "/restricted.pdf"), withOptions: [.ownerPasswordOption: "owner"])
try! Data("not a pdf".utf8).write(to: URL(fileURLWithPath: out + "/fake.pdf"))
let styled = NSMutableAttributedString(string: "Quarterly Report\n", attributes: [.font: NSFont.boldSystemFont(ofSize: 24)])
styled.append(NSAttributedString(string: "Sentinel paragraph with zebra keyword.\n", attributes: [.font: NSFont.systemFont(ofSize: 12)]))
let types: [(String, NSAttributedString.DocumentType)] = [("docx", .officeOpenXML), ("doc", .docFormat), ("odt", .openDocument), ("rtf", .rtf)]
for (ext, type) in types {
    let data = try! styled.data(from: NSRange(location: 0, length: styled.length), documentAttributes: [.documentType: type])
    try! data.write(to: URL(fileURLWithPath: out + "/report.\(ext)"))
}
let long = NSAttributedString(string: (1...400).map { "Line \($0) of a long document that must span several pages." }.joined(separator: "\n"),
                              attributes: [.font: NSFont.systemFont(ofSize: 12)])
try! long.data(from: NSRange(location: 0, length: long.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML])
    .write(to: URL(fileURLWithPath: out + "/long.docx"))
try! Data("<html><body>spoof<img src='https://example.com/x.png'></body></html>".utf8)
    .write(to: URL(fileURLWithPath: out + "/spoof.docx"))
// A .docx with a red 200×100 pt picture rotated -90° between two paragraphs, zipped with deflate.
let pkg = URL(fileURLWithPath: out + "/pictures-src")
try? FileManager.default.removeItem(at: pkg)
for dir in ["_rels", "word/_rels", "word/media"] {
    try! FileManager.default.createDirectory(at: pkg.appendingPathComponent(dir), withIntermediateDirectories: true)
}
func put(_ path: String, _ text: String) { try! Data(text.utf8).write(to: pkg.appendingPathComponent(path)) }
put("[Content_Types].xml", """
<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">\
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>\
<Default Extension="xml" ContentType="application/xml"/><Default Extension="png" ContentType="image/png"/>\
<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>
""")
put("_rels/.rels", """
<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>
""")
put("word/_rels/document.xml.rels", """
<?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
<Relationship Id="rId7" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/red.png"/></Relationships>
""")
put("word/document.xml", """
<?xml version="1.0" encoding="UTF-8"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" \
xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" \
xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><w:body>\
<w:p><w:r><w:t>Before the picture walrus.</w:t></w:r></w:p>\
<w:p><w:r><w:drawing><wp:inline><wp:extent cx="2540000" cy="1270000"/><wp:docPr id="1" name="Picture 1"/><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">\
<pic:pic><pic:blipFill><a:blip r:embed="rId7"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm rot="-5400000"><a:off x="0" y="0"/><a:ext cx="2540000" cy="1270000"/></a:xfrm>\
<a:prstGeom prst="rect"/></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>\
<w:p><w:r><w:t>After the picture walrus.</w:t></w:r></w:p></w:body></w:document>
""")
let red = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 400, pixelsHigh: 200, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: red)
NSColor.red.setFill(); NSRect(x: 0, y: 0, width: 400, height: 200).fill()
NSGraphicsContext.current = nil
try! red.representation(using: .png, properties: [:])!.write(to: pkg.appendingPathComponent("word/media/red.png"))
let zipped = out + "/pictures.docx"
try? FileManager.default.removeItem(atPath: zipped)
let zip = Process()
zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
zip.currentDirectoryURL = pkg
zip.arguments = ["-q", "-r", "-X", zipped, "[Content_Types].xml", "_rels", "word"]
try! zip.run(); zip.waitUntilExit()
precondition(zip.terminationStatus == 0, "zip failed")
print("ok")
