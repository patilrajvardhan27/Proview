// Builds the practice document, Resources/Getting Started.pdf. It ships inside the app
// (Help ▸ Open Practice Document).
// Run with: swift scripts/make-guide.swift   (Command Line Tools are enough)
import AppKit
import PDFKit

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let output = root.appendingPathComponent("Resources/Getting Started.pdf")
let paper = CGRect(x: 0, y: 0, width: 612, height: 792)
let margin: CGFloat = 72
let width = paper.width - margin * 2

let blue = NSColor(srgbRed: 0.145, green: 0.388, blue: 0.922, alpha: 1)
let soft = NSColor(srgbRed: 0.933, green: 0.953, blue: 0.996, alpha: 1)
let ink = NSColor(srgbRed: 0.11, green: 0.13, blue: 0.18, alpha: 1)
let muted = NSColor(srgbRed: 0.36, green: 0.4, blue: 0.48, alpha: 1)

func font(_ size: CGFloat, _ face: String = "HelveticaNeue") -> NSFont { NSFont(name: face, size: size)! }
let bold = "HelveticaNeue-Bold", medium = "HelveticaNeue-Medium"

func styled(_ text: String, _ font: NSFont, _ color: NSColor = ink, spacing: CGFloat = 3.5) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineSpacing = spacing
    return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
}

let data = NSMutableData()
var box = paper
let context = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &box,
                        [kCGPDFContextTitle: "Getting Started with ProView"] as CFDictionary)!
/// Distance from the top of the page to the next thing drawn.
var y: CGFloat = 0
var pageNumber = 0
/// Table of contents entries; `page` counts from 1.
var sections: [(title: String, page: Int, top: CGFloat)] = []

func beginPage() {
    context.beginPDFPage(nil)
    pageNumber += 1
    y = margin
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
}

func endPage() {
    let number = styled("\(pageNumber)", font(9), muted)
    number.draw(at: CGPoint(x: paper.midX - number.size().width / 2, y: 40))
    context.endPDFPage()
}

/// Draws `text` at the current position and moves below it.
func draw(_ text: NSAttributedString, x: CGFloat = margin, width: CGFloat = width, after gap: CGFloat = 10) {
    let height = ceil(text.boundingRect(with: CGSize(width: width, height: 2000), options: [.usesLineFragmentOrigin]).height)
    precondition(y + height < paper.height - 56, "page \(pageNumber) is too full at: \(text.string.prefix(40))")
    text.draw(with: CGRect(x: x, y: paper.height - y - height, width: width, height: height), options: [.usesLineFragmentOrigin])
    y += height + gap
}

func body(_ text: String, after gap: CGFloat = 10) { draw(styled(text, font(11.5)), after: gap) }

func section(_ title: String) {
    sections.append((title, pageNumber, y))
    draw(styled(title, font(17, bold)), after: 8)
}

func steps(_ items: [String]) {
    for (index, item) in items.enumerated() {
        let top = y
        draw(styled("\(index + 1).", font(11.5, bold), blue), x: margin, width: 20, after: 0)
        y = top
        draw(styled(item, font(11.5)), x: margin + 22, width: width - 22, after: 6)
    }
    y += 8
}

/// Text on a pale panel: the passages to practise on.
func panel(_ text: NSAttributedString) {
    let inset: CGFloat = 16
    let height = ceil(text.boundingRect(with: CGSize(width: width - inset * 2, height: 2000), options: [.usesLineFragmentOrigin]).height)
    context.setFillColor(soft.cgColor)
    context.addPath(CGPath(roundedRect: CGRect(x: margin, y: paper.height - y - height - inset * 2, width: width, height: height + inset * 2),
                           cornerWidth: 10, cornerHeight: 10, transform: nil))
    context.fillPath()
    y += inset
    draw(text, x: margin + inset, width: width - inset * 2, after: inset + 14)
}

// MARK: Page 1

beginPage()
if let icon = NSImage(contentsOf: root.appendingPathComponent("Resources/AppIcon.icns")) {
    // Only the 256-pixel picture: the largest would add over a megabyte to the file.
    icon.representations.filter { $0.pixelsWide != 256 }.forEach(icon.removeRepresentation)
    icon.draw(in: CGRect(x: margin - 6, y: paper.height - y - 64, width: 72, height: 72))
    y += 80
}
draw(styled("Getting Started with ProView", font(27, bold)), after: 8)
draw(styled("Five short things to try. This is a practice document, so mark it up however you like.", font(13), muted), after: 26)

section("Open a document")
body("Press ⌘O, drop a file on the ProView icon in the Dock, or drop it on the welcome window. ProView opens PDF, Word (.docx and .doc), OpenDocument and RTF files. "
     + "Word-type files open as PDF copies, and the original file is never changed.", after: 22)

section("Find your way around")
steps(["Press ⌥⌘S to show or hide the sidebar.",
       "Press ⌥⌘2 for the table of contents, then click “Ask a question” to jump there. Press ⌘[ to come back.",
       "Press ⌘D to bookmark this page. Bookmarks are listed under ⌥⌘4.",
       "Press ⌘F and type “lantern”. The word appears three times in this document outside this sentence."])
body("ProView remembers the page you were on and returns to it the next time you open the file.")
endPage()

// MARK: Page 2

beginPage()
section("Mark it up")
body("Choose a tool from the toolbar or press its shortcut, then drag across the text below.")
steps(["Press ⌃⌘H and drag across the first sentence to highlight it.",
       "Press ⌃⌘U and underline the second sentence.",
       "Press ⌃⌘N and click in the margin to add a note.",
       "Press ⌃⌘A to go back to selecting, click your highlight, and press Delete to remove it."])
panel(styled("Reading with a pen in hand changes how you read. You slow down at the lines that matter and pass quickly over the ones that don’t. "
             + "When you come back a month later, your marks take you straight to them.", font(12.5, "Georgia"), spacing: 5))
body("Everything you add is saved in the PDF, so other PDF readers show it too. ⌘Z undoes any change.", after: 24)

section("Ask a question")
body("Word search finds the words you type. Question search finds the lines that answer you, even when they use different words. "
     + "It is optional, and it uses your own API key.")
steps(["Open Settings (⌘,) and choose Question Search.",
       "Pick a platform, such as Claude, ChatGPT or Gemini. The ⓘ button opens its guide to getting a key.",
       "Paste the key and click Save. It is kept in your Mac’s keychain."])
body("Then press ⌥⌘F, type a question about the story on the next page, and press Return. "
     + "The lines that answer it are highlighted, and a one-line answer appears at the foot of the page.")
endPage()

// MARK: Page 3

beginPage()
draw(styled("The Lighthouse at Pell Point", font(17, bold)), after: 10)
panel(styled("The lighthouse at Pell Point was finished in 1871, two years later than planned, because the first shipment of granite went down with the barge that carried it. "
             + "Its lantern could be seen from nineteen miles out on a clear night.\n\n"
             + "Ada Merrow kept the light for thirty-four years. She climbed the 162 steps twice every evening, once to light the lantern and once, near midnight, to trim the wick. "
             + "On Sundays her brother Tom took the watch so that she could row to the mainland for supplies and letters.\n\n"
             + "The lamp was converted to electricity in 1926. Merrow, who had retired by then, was asked whether she missed the work. "
             + "She said she missed the quiet, but not the stairs. The old lantern is now in the harbour museum, where visitors may light it once a year.",
             font(12.5, "Georgia"), spacing: 5))
draw(styled("Questions to try", font(13, medium)), after: 6)
steps(["Why did construction run late?",
       "Who covered for the keeper on her day off?",
       "What did she dislike about the job?"])
y += 12
section("Before you ask about private documents")
body("Once a key is saved, ProView sends a document’s text to the platform you chose, both when the document opens and when you ask a question. "
     + "To send it only when you ask, turn off “Send each document to the AI when it opens” in Settings ▸ Question Search. "
     + "The platform bills your key for each request; Settings ▸ Usage keeps count. Without a saved key, nothing is sent.")
endPage()

// MARK: Page 4

beginPage()
section("Shortcuts")
let shortcuts = [("⌘O", "Open a document"), ("⌘F", "Find words"), ("⌥⌘F", "Ask a question"), ("⌘G", "Next result"),
                 ("⌥⌘S", "Show or hide the sidebar"), ("⌥⌘G", "Go to a page"), ("⌘D", "Bookmark this page"),
                 ("⌘9", "Zoom to fit"), ("⌥⌘0", "Zoom to width"), ("⌃⌘H", "Highlight"), ("⌃⌘U", "Underline"),
                 ("⌃⌘N", "Note"), ("⌃⌘T", "Text box"), ("⌃⌘P", "Draw"), ("⌃⌘A", "Select"), ("⌘,", "Settings"), ("⌘?", "Open the guide")]
for (keys, name) in shortcuts {
    let top = y
    draw(styled(keys, font(12, medium), blue), width: 70, after: 0)
    y = top
    draw(styled(name, font(12)), x: margin + 80, width: width - 80, after: 9)
}
y += 10
body("The guide and a fresh copy of this document are always in ProView’s Help menu.")
endPage()

context.closePDF()

/// Adds a table of contents as an incremental update: a new catalog that points at outline
/// entries appended to the file. Written by hand because, on macOS 27, neither PDFKit nor
/// CGPDFContextSetOutline puts an outline in the files they write.
func addingOutline(to pdf: Data) -> Data {
    let source = String(decoding: pdf, as: Unicode.ASCII.self)
    func last(_ pattern: String) -> String {
        let regex = try! NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators])
        guard let match = regex.matches(in: source, range: NSRange(source.startIndex..., in: source)).last,
              let range = Range(match.range(at: 1), in: source) else { fatalError("Unexpected PDF structure: \(pattern)") }
        return String(source[range])
    }
    let catalog = Int(last(#"/Root (\d+) 0 R"#))!, count = Int(last(#"/Size (\d+)"#))!
    let pages = last(#"/Kids \[(.*?)\]"#).components(separatedBy: " 0 R").compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    precondition(pages.count == pageNumber, "Every page should be listed directly under the page tree")

    var result = pdf
    var offsets: [(object: Int, offset: Int)] = []
    func append(_ text: String) { result.append(Data(text.utf8)) }
    func object(_ number: Int, _ dictionary: String) {
        offsets.append((number, result.count))
        append("\(number) 0 obj\n<< \(dictionary) >>\nendobj\n")
    }
    append("\n")
    object(catalog, last("\(catalog) 0 obj\\s*<<(.*?)>>") + " /Outlines \(count) 0 R")
    object(count, "/Type /Outlines /First \(count + 1) 0 R /Last \(count + sections.count) 0 R /Count \(sections.count)")
    for (index, entry) in sections.enumerated() {
        let number = count + 1 + index
        var links = index > 0 ? " /Prev \(number - 1) 0 R" : ""
        if index < sections.count - 1 { links += " /Next \(number + 1) 0 R" }
        object(number, "/Title (\(entry.title)) /Parent \(count) 0 R\(links) "
               + "/Dest [\(pages[entry.page - 1]) 0 R /XYZ 0 \(Int(paper.height - entry.top + 14)) null]")
    }
    let table = result.count
    append("xref\n0 1\n0000000000 65535 f \n")
    for entry in offsets { append("\(entry.object) 1\n\(String(format: "%010d", entry.offset)) 00000 n \n") }
    append("trailer\n<< /Size \(count + 1 + sections.count) /Root \(catalog) 0 R /Prev \(last(#"startxref\s+(\d+)"#)) >>\nstartxref\n\(table)\n%%EOF\n")
    return result
}

let finished = addingOutline(to: data as Data)
guard let document = PDFDocument(data: finished), document.outlineRoot?.numberOfChildren == sections.count else {
    fatalError("The table of contents could not be read back")
}
try finished.write(to: output)
print("Wrote \(output.path) (\(document.pageCount) pages)")
