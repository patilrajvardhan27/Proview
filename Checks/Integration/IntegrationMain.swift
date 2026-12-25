// End-to-end checks of the app layer (documents, permissions, undo, pages, search, export)
// compiled together with the app sources. Run via scripts/run-checks.sh.
import AppKit
import PDFKit
import ReaderCore

var failures = 0, total = 0
func check(_ c: Bool, _ m: String) { total += 1; if !c { failures += 1; print("FAIL:", m) } }
let dir = URL(fileURLWithPath: CommandLine.arguments[1])
func open(_ name: String) throws -> ReaderDocument {
    let d = ReaderDocument(); try d.read(from: dir.appendingPathComponent(name), ofType: "com.adobe.pdf"); return d
}

// Plain document
let doc = try open("sample.pdf")
let pdf = doc.pdf!
check(pdf.pageCount == 12, "page count")
check(doc.access.canModify(pdf), "plain modifiable")
check((try? doc.data(ofType: "com.adobe.pdf")) != nil, "plain save")

// Fake file
check((try? open("fake.pdf")) == nil, "fake rejected")

// Locked
let locked = try open("locked.pdf")
check(locked.pdf!.isLocked, "locked")
check((try? locked.data(ofType: "com.adobe.pdf")) == nil, "locked cannot save")
check(!locked.unlock(with: "nope"), "wrong password")
check(locked.unlock(with: "secret"), "right password")
check(locked.access.canModify(locked.pdf!), "owner unlocked can modify")
let lockedData = try locked.data(ofType: "com.adobe.pdf")
let relocked = PDFDocument(data: lockedData)!
check(relocked.isLocked && relocked.unlock(withPassword: "secret"), "re-saved stays encrypted")

// Restricted (owner password only)
let restricted = try open("restricted.pdf")
let rp = restricted.pdf!
check(!rp.isLocked && rp.isEncrypted, "restricted opens without password")
check(!restricted.access.canModify(rp), "restricted not modifiable")
check(restricted.access.canRequestOwnerAccess(rp), "owner access offered")
check((try? restricted.data(ofType: "com.adobe.pdf")) == nil, "restricted save blocked")
check(restricted.unlock(with: "owner") && restricted.access.canModify(rp), "owner elevation")
let rData = try restricted.data(ofType: "com.adobe.pdf")
let rRe = PDFDocument(data: rData)!
check(!rRe.isLocked && rRe.isEncrypted, "restricted stays owner-protected, opens freely")

// Annotations + undo
let undo = UndoManager(); undo.groupsByEvent = false
var changes = 0
let recorder = UndoRecorder(undoManager: { undo }, didChange: { changes += 1 })
let editor = AnnotationEditor(recorder: recorder)
let page0 = pdf.page(at: 0)!
let before = page0.annotations.count
let sel = pdf.findString("alpha", withOptions: .caseInsensitive).first!
let marks = AnnotationFactory.markups(for: sel, subtype: .highlight, color: .yellow)
check(marks.count == 1 && marks[0].0.quadrilateralPoints?.count == 4, "markup quads")
undo.beginUndoGrouping(); editor.add(marks, actionName: "Add Highlight"); undo.endUndoGrouping()
check(page0.annotations.count == before + 1, "annotation added")
undo.undo(); check(page0.annotations.count == before, "undo add")
undo.redo(); check(page0.annotations.count == before + 1, "redo add")
let ink = AnnotationFactory.ink(points: [CGPoint(x: 100, y: 100), CGPoint(x: 150, y: 180)], color: .red)!
check(ink.bounds.minX < 100 && ink.bounds.maxY > 180, "ink bounds hug stroke")
let note = AnnotationFactory.note(at: CGPoint(x: 300, y: 300), text: "hello", color: .blue)
undo.beginUndoGrouping(); editor.add([(note, page0)], actionName: "Note"); undo.endUndoGrouping()
undo.beginUndoGrouping(); editor.setText("changed", on: note); undo.endUndoGrouping()
undo.undo(); check(note.contents == "hello", "undo text edit")
let saved = PDFDocument(data: pdf.dataRepresentation()!)!
check(saved.page(at: 0)!.annotations.contains { $0.type == "Highlight" } &&
      saved.page(at: 0)!.annotations.contains { $0.type == "Text" }, "annotations persisted")

// Pages
let pages = PageEditor(recorder: recorder, document: { pdf })
var events: [PageChange] = []; pages.onChange = { events.append($0) }
let first = pdf.page(at: 0)!
undo.beginUndoGrouping(); try pages.delete(at: 0); undo.endUndoGrouping()
check(pdf.pageCount == 11, "delete page")
undo.undo(); check(pdf.pageCount == 12 && pdf.page(at: 0) === first, "undo delete restores same page")
undo.beginUndoGrouping(); pages.insertBlankPage(after: 0); undo.endUndoGrouping()
check(pdf.pageCount == 13 && (pdf.page(at: 1)!.string ?? "").isEmpty, "blank inserted")
undo.undo(); check(pdf.pageCount == 12, "undo insert")
undo.beginUndoGrouping(); pages.move(from: 0, to: 1); undo.endUndoGrouping()
check(pdf.page(at: 1) === first, "move page")
undo.undo(); check(pdf.page(at: 0) === first, "undo move")
undo.beginUndoGrouping(); pages.move(from: 0, to: 5); undo.endUndoGrouping(); check(pdf.page(at: 5) === first, "long move"); undo.undo(); check(pdf.page(at: 0) === first, "undo long move")
undo.beginUndoGrouping(); pages.rotate(first, by: -90); undo.endUndoGrouping()
check(first.rotation == 270, "rotate left")
undo.undo(); check(first.rotation == 0, "undo rotate")
let single = PDFDocument(); single.insert(PDFPage(), at: 0)
let singleEditor = PageEditor(recorder: recorder, document: { single })
check((try? singleEditor.delete(at: 0)) == nil && single.pageCount == 1, "last page protected")

// Search
let search = DocumentSearch()
var done = false
search.onUpdate = { if !search.isSearching && !search.query.isEmpty { done = true } }
search.search("ALPHA", in: pdf)
let deadline = Date().addingTimeInterval(10)
while !done && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
check(search.matches.count == 12, "search finds 12 (got \(search.matches.count))")
check(search.step(forward: false)?.pageIndex == 11, "previous wraps to last")
check(search.step(forward: true)?.pageIndex == 0, "next wraps to first")
search.search("alpha", in: pdf); search.search("", in: pdf)
check(search.matches.isEmpty && !search.isSearching, "cancel/clear")

// Export
let extract = PDFDocument(data: try ExportService.extract([0, 2], from: pdf))!
check(extract.pageCount == 2 && pdf.pageCount == 12, "extract pages leaves source intact")
let enc = PDFDocument(data: try ExportService.encrypted(pdf, password: "pw"))!
check(enc.isLocked && enc.unlock(withPassword: "pw"), "password export")
let png = ImageFormat.png.render(page0)!
let rep = NSBitmapImageRep(data: png)!
check(rep.pixelsWide == 1224 && rep.pixelsHigh == 1584, "png at 2x (\(rep.pixelsWide)x\(rep.pixelsHigh))")
first.rotation = 90
let rot = NSBitmapImageRep(data: ImageFormat.jpeg.render(first)!)!
check(rot.pixelsWide == 1584, "rotated render is landscape")
first.rotation = 0
check(!DocumentInfoSheet.rows(for: pdf, fileURL: nil).isEmpty, "info rows")
check(DisplayLayout(mode: .twoUp) == .twoUp, "layout round trip")
// Word-processing conversion
for ext in ["docx", "doc", "odt", "rtf"] {
    let converted = try? DocumentLoader.load(dir.appendingPathComponent("report.\(ext)"))
    check(converted?.pageCount == 1, "\(ext) converts to one page")
    check(converted?.string?.contains("zebra") == true, "\(ext) text searchable")
    check(converted?.documentAttributes?[PDFDocumentAttribute.titleAttribute] != nil, "\(ext) has title")
}
let longDoc = try DocumentLoader.load(dir.appendingPathComponent("long.docx"))
check(longDoc.pageCount > 5, "long docx paginates (\(longDoc.pageCount) pages)")
check(longDoc.string?.contains("Line 400 of") == true, "no text lost at the end")
check(longDoc.string?.contains("Line 1 of") == true, "no text lost at the start")
check((try? DocumentLoader.load(dir.appendingPathComponent("spoof.docx"))) == nil, "HTML disguised as docx rejected")
// Word pictures: the system importer drops them; ProView must put them back, rotated as in Word.
let pictured = try DocumentLoader.load(dir.appendingPathComponent("pictures.docx"))
check(pictured.pageCount == 1, "pictured docx is one page (\(pictured.pageCount))")
check(pictured.string?.contains("Before the picture walrus") == true &&
      pictured.string?.contains("After the picture walrus") == true, "text around picture kept")
func redBounds(_ page: PDFPage) -> CGRect? {
    let size = page.bounds(for: .mediaBox).size
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.white.setFill(); NSRect(origin: .zero, size: size).fill()
    page.draw(with: .mediaBox, to: NSGraphicsContext.current!.cgContext)
    NSGraphicsContext.current = nil
    var box: CGRect?
    for y in stride(from: 0, to: rep.pixelsHigh, by: 2) {
        for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
            guard let c = rep.colorAt(x: x, y: y), c.redComponent > 0.9, c.greenComponent < 0.2 else { continue }
            box = box?.union(CGRect(x: x, y: y, width: 1, height: 1)) ?? CGRect(x: x, y: y, width: 1, height: 1)
        }
    }
    return box
}
let red = redBounds(pictured.page(at: 0)!)
check(red != nil, "picture drawn on the page")
if let red {
    check(abs(red.width - 100) <= 4 && abs(red.height - 200) <= 4,
          "picture rotated to 100×200 pt (got \(Int(red.width))×\(Int(red.height)))")
}
check(pictured.page(at: 0)!.annotations.isEmpty, "picture is page content, not an annotation")

let wordDoc = ReaderDocument()
try wordDoc.loadConverted(from: dir.appendingPathComponent("report.docx"), format: .docx)
check(wordDoc.fileURL == nil && wordDoc.fileType == "com.adobe.pdf", "converted doc is an unsaved PDF")
check(wordDoc.displayName == "report", "converted display name")
check(wordDoc.stateURL?.lastPathComponent == "report.docx", "state keyed to source")
let wordData = try wordDoc.data(ofType: "com.adobe.pdf")
check(PDFDocument(data: wordData)?.pageCount == 1, "converted doc saves as PDF")
// Question search: stubbed service picks passages; they become highlights in the view.
final class AnswerStub: HTTPTransport, @unchecked Sendable {
    let pick: @Sendable (String) -> [Int]
    init(pick: @escaping @Sendable (String) -> [Int]) { self.pick = pick }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let body = String(data: request.httpBody ?? Data(), encoding: .utf8) ?? ""
        let ids = pick(body)
        // The answer arrives with a stray line break and bullet, which ProView must clean up.
        let answer = ids.isEmpty ? "" : "* The keyword alpha appears on page 3.\\\\nIt is there."
        let text = "{\\\"passage_ids\\\": \(ids), \\\"answer\\\": \\\"\(answer)\\\"}"
        let json = "{\"content\":[{\"type\":\"text\",\"text\":\"\(text)\"}],\"stop_reason\":\"end_turn\"}"
        return (Data(json.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}
let askDoc = try open("sample.pdf")
let askSession = ReaderSession()
askSession.attach(askDoc)
// Pick the passage on page 3 that mentions "page 3".
let stub = AnswerStub { body in
    let lines = body.components(separatedBy: "\\n")
    return lines.compactMap { line -> Int? in
        guard line.contains("(page 3)"), line.contains("alpha on page 3") else { return nil }
        return Int(line.dropFirst().prefix { $0.isNumber })
    }
}
var askError: Error?
askSession.ask("Where is page three's keyword?", provider: .anthropic, apiKey: "test", model: "", transport: stub) { askError = $0 }
let askDeadline = Date().addingTimeInterval(10)
while askSession.search.isSearching && Date() < askDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
check(askError == nil, "question search succeeded (\(String(describing: askError)))")
check(askSession.search.mode == .question && askSession.search.matches.count == 1, "one answer passage (\(askSession.search.matches.count))")
check(askSession.search.matches.first?.pageIndex == 2, "answer on page 3")
let answerPage = askDoc.pdf!.page(at: 2)!
let answers = answerPage.annotations.filter { $0.userName == AnnotationFactory.answerUserName }
check(answers.count == 1, "one answer line written on the passage's page (\(answers.count))")
check(answers.first?.contents == "* The keyword alpha appears on page 3. It is there.",
      "answer is one line starting with * (\(answers.first?.contents ?? "nil"))")
check(answers.first?.type == "FreeText" && (answers.first?.color.alphaComponent ?? 1) == 0, "answer line is plain text, not highlighted")
check((answers.first?.bounds.minY ?? 999) < answerPage.bounds(for: .cropBox).minY + 40, "answer line at the bottom of the page")
check(askSession.search.matches.allSatisfy { $0.selection.string?.contains("The keyword alpha appears") != true },
      "generated line isn't part of the highlights")
let otherPages = (0..<askDoc.pdf!.pageCount).filter { $0 != 2 }
check(otherPages.allSatisfy { i in !askDoc.pdf!.page(at: i)!.annotations.contains { $0.userName == AnnotationFactory.answerUserName } },
      "answer only on the most relevant page")
// The answer is shown, not saved: it isn't an edit and Undo doesn't touch it.
check(!askDoc.isDocumentEdited, "a written answer doesn't mark the document edited")
askDoc.undoManager?.undo()
check(answerPage.annotations.contains { $0.userName == AnnotationFactory.answerUserName }, "answer line isn't an undo step")
askDoc.undoManager?.redo()
let highlighted = (askSession.search.matches.first?.selection.string ?? "")
    .split(whereSeparator: \.isWhitespace).joined(separator: " ")
check(highlighted.contains("alpha on page 3"), "highlight covers the answering line")
check(highlighted.count < 200, "highlight is a few lines, not the whole page (\(highlighted.count) chars)")
check(askSession.pdfView.highlightedSelections?.count == 1, "answer highlighted in view")
check(askSession.passageCache?.isEmpty == false, "passages cached for follow-up questions")
let blank = AnswerStub { _ in [] }
askSession.ask("Unanswerable?", provider: .anthropic, apiKey: "test", model: "", transport: blank) { askError = $0 }
while askSession.search.isSearching && Date() < askDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
check(askSession.search.matches.isEmpty && askSession.pdfView.highlightedSelections == nil, "no answer clears highlights")
// Page layouts: each one applies and keeps the page being read.
/// Lets PDFKit finish laying out, as the app's run loop would.
func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.2)) }
let layoutSession = ReaderSession()
layoutSession.attach(try open("sample.pdf"))
let layoutWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 900), styleMask: [.titled],
                            backing: .buffered, defer: false)
layoutWindow.contentView = layoutSession.pdfView
layoutSession.pdfView.layoutDocumentView()
for layout in DisplayLayout.allCases {
    layoutSession.goToPage(6)
    layoutSession.setLayout(layout)
    settle()
    check(layoutSession.pdfView.displayMode == layout.mode, "\(layout.title) applied")
    let page = layoutSession.currentPageIndex
    // Side by side, page 7 may share its spread with page 6 or 8.
    check(layout.showsTwoPages ? (5...7).contains(page) : page == 6, "\(layout.title) keeps the page (\(page + 1))")
}
layoutSession.setLayout(.singleContinuous)
check(!DisplayOption.bookMode.isAvailable(in: layoutSession.pdfView), "book mode off outside two-page layouts")
let bookBefore = layoutSession.pdfView.displaysAsBook
layoutSession.toggle(.bookMode)
check(layoutSession.pdfView.displaysAsBook == bookBefore, "unavailable option not toggled")
layoutSession.setLayout(.twoUp)
layoutSession.toggle(.bookMode)
check(layoutSession.pdfView.displaysAsBook != bookBefore, "book mode toggles with two pages")
let gapsBefore = layoutSession.pdfView.displaysPageBreaks
layoutSession.goToPage(4)
layoutSession.toggle(.pageBreaks)
settle()
check(layoutSession.pdfView.displaysPageBreaks != gapsBefore, "page gaps toggle")
check((3...5).contains(layoutSession.currentPageIndex), "page gaps keep the page")
// Answer lines use the document's own font and stay that way after saving and reopening.
do {
    let data = NSMutableData()
    var media = CGRect(x: 0, y: 0, width: 612, height: 792)
    let context = CGContext(consumer: CGDataConsumer(data: data as CFMutableData)!, mediaBox: &media, nil)!
    context.beginPDFPage(nil)
    let body = NSAttributedString(string: String(repeating: "Either party may end this agreement with notice. ", count: 20),
                                  attributes: [.font: NSFont(name: "Georgia", size: 11)!])
    CTFrameDraw(CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(body), CFRange(),
                                         CGPath(rect: CGRect(x: 72, y: 400, width: 468, height: 300), transform: nil), nil), context)
    context.endPDFPage(); context.closePDF()
    let pdf = PDFDocument(data: data as Data)!
    let page = pdf.page(at: 0)!
    let line = AnnotationFactory.answerLine("* Either side can leave with notice.", on: page, matching: NSRange(location: 0, length: 40))
    check(line is AnswerLineAnnotation, "answer line draws itself as vector text")
    check(line.font?.familyName == "Georgia" && line.font?.pointSize == 11, "answer line uses the page's font and size (\(line.font?.fontName ?? "-"))")
    page.addAnnotation(line)
    let reopened = PDFDocument(data: pdf.dataRepresentation()!)!
    AnnotationFactory.adoptAnswerLines(in: reopened)
    let back = reopened.page(at: 0)!.annotations.first { $0.userName == AnnotationFactory.answerUserName }
    check(back is AnswerLineAnnotation && back?.font?.familyName == "Georgia", "reopened answer line keeps the page's font")
    check(reopened.page(at: 0)!.annotations.filter { $0.userName == AnnotationFactory.answerUserName }.count == 1, "reopening doesn't duplicate answer lines")

    // Where the answer's ink goes: not into PDFKit's page-sized annotation bitmap (drawn off the
    // main thread, then enlarged when zoomed), but into the page pass, export and other paths.
    func inked(_ draw: (CGContext) -> Void) -> Bool {
        let context = CGContext(data: nil, width: 1224, height: 1584, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 1224, height: 1584))
        context.scaleBy(x: 2, y: 2)
        draw(context)
        let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
        // Each row only: the padding at the end of a row is never drawn and holds garbage.
        return (0..<1584).contains { row in (0..<1224).contains { pixels[row * context.bytesPerRow + $0] < 128 } }
    }
    nonisolated(unsafe) let answer = line
    check(inked { answer.draw(with: .mediaBox, in: $0) }, "answer draws itself when PDFKit renders it (save, print, export)")
    check(!line.shouldDisplay, "answer is hidden from PDFKit's own (soft) drawing in the viewer")
    let saved = AnnotationFactory.withoutAnswerLines(in: pdf) { pdf.dataRepresentation()! }
    let inFile = PDFDocument(data: saved)!.page(at: 0)!.annotations.contains { $0.userName == AnnotationFactory.answerUserName }
    check(!inFile, "answer line is never saved into the file")
    check(page.annotations.contains { $0 === line }, "answer line stays on screen after saving")
    let exported = ImageFormat.allCases.first.flatMap { $0.render(page) }
    check(exported != nil, "page with an answer exports as an image")
    check(inked { ReaderPDFView().drawPagePost(page, to: $0) }, "viewer draws the answer with the page at full resolution")
}
// Asking a question doesn't edit the document: closing it writes nothing.
do {
    let doc = try open("sample.pdf")
    let page = doc.pdf!.page(at: 0)!
    let editor = AnnotationEditor(recorder: UndoRecorder(undoManager: { doc.undoManager }, didChange: {}))
    let answer = AnnotationFactory.answerLine("* An answer.", on: page)
    editor.add([(answer, page)], actionName: "Add Answer")
    check(!doc.isDocumentEdited, "adding an answer doesn't mark the document edited")
    check(doc.undoManager?.canUndo != true, "adding an answer isn't an undo step")
    editor.remove(answer)
    check(!doc.isDocumentEdited && !page.annotations.contains { $0 === answer }, "removing an answer isn't an edit either")
    editor.add([(answer, page)], actionName: "Add Answer")
    let written = try doc.data(ofType: ReaderDocument.pdfType)
    check(PDFDocument(data: written)?.page(at: 0)?.annotations.contains { $0.userName == AnnotationFactory.answerUserName } == false,
          "saving the document leaves the answer out")
} catch {
    check(false, "answer save checks: \(error)")
}
// The practice document opens as an untitled copy, so nothing can be written into the app.
do {
    let bundled = URL(fileURLWithPath: "Resources/Getting Started.pdf")
    let practice = ReaderDocument()
    try practice.loadCopy(of: bundled)
    check(practice.fileURL == nil && practice.displayName == "Getting Started", "practice document is an untitled copy")
    check(practice.windowSubtitle.isEmpty, "practice document isn't described as converted")
    check(practice.access.canModify(practice.pdf!), "practice document can be marked up")
    let contents = practice.pdf!.outlineRoot
    let entries = (0..<(contents?.numberOfChildren ?? 0)).compactMap { contents?.child(at: $0)?.label }
    check(entries.contains("Ask a question") && entries.last == "Shortcuts", "practice document has the contents its steps mention")
    // Its find exercise says how many matches there are, not counting the exercise itself.
    check(practice.pdf!.findString("lantern", withOptions: .caseInsensitive).count == 4, "practice find exercise matches the text")
    check((try? practice.data(ofType: ReaderDocument.pdfType)) != nil, "practice document can be saved elsewhere")
} catch {
    check(false, "practice document: \(error)")
}
// Dropping files on the welcome window: only the kinds ProView opens are accepted.
do {
    let pasteboard = NSPasteboard(name: NSPasteboard.Name("ProViewChecks"))
    defer { pasteboard.releaseGlobally() }
    func dropped(_ names: [String]) -> [String] {
        pasteboard.clearContents()
        pasteboard.writeObjects(names.map { dir.appendingPathComponent($0) as NSURL })
        return DroppedDocuments.urls(on: pasteboard).map(\.lastPathComponent)
    }
    check(dropped(["sample.pdf", "report.docx"]) == ["sample.pdf", "report.docx"], "PDF and Word files can be dropped")
    check(dropped(["pictures-src"]).isEmpty, "a folder can't be dropped")
    pasteboard.clearContents()
    pasteboard.writeObjects([URL(string: "https://example.com/a.pdf")! as NSURL])
    check(DroppedDocuments.urls(on: pasteboard).isEmpty, "a web address can't be dropped")
}
// The guide and welcome windows keep their size: long content must not stretch them off screen.
for (name, controller) in [("guide", GuideWindowController.shared as NSWindowController), ("welcome", WelcomeWindowController.shared)] {
    if name == "welcome" { controller.showWindow(nil) }
    controller.window?.layoutIfNeeded()
    check(controller.window?.frame.size == WelcomeWindowController.size, "\(name) window keeps its size (\(controller.window?.frame.size ?? .zero))")
    controller.close()
}
print("\(total - failures)/\(total) integration checks passed")
exit(failures == 0 ? 0 : 1)
