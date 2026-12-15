import Foundation

/// A picture placed in the body of a Word document.
public struct WordPicture: Equatable, Sendable {
    /// Index of the body paragraph that holds the picture.
    public var paragraphIndex: Int
    /// UTF-16 offset of the picture within that paragraph's text.
    public var offset: Int
    /// Path of the image inside the package, e.g. `word/media/image1.png` (lowercased).
    public var mediaPath: String
    /// Display size in points, before rotation, when the document states one.
    public var width: Double?
    public var height: Double?
    /// Clockwise rotation in degrees.
    public var rotation: Double = 0
    public var flipsHorizontally = false
    public var flipsVertically = false
    /// Fractions (0...1) trimmed from each edge of the source image.
    public var cropLeft = 0.0, cropTop = 0.0, cropRight = 0.0, cropBottom = 0.0

    public init(paragraphIndex: Int, offset: Int, mediaPath: String) {
        self.paragraphIndex = paragraphIndex
        self.offset = offset
        self.mediaPath = mediaPath
    }
}

/// The body paragraphs of a Word document and the pictures within them.
public struct WordBody: Equatable, Sendable {
    public var paragraphs: [String] = []
    public var pictures: [WordPicture] = []
}

/// Finds the pictures in a .docx package.
///
/// The system Word importer drops images, so ProView reads `word/document.xml`
/// itself and records where each picture sits. External (linked) images are
/// ignored: nothing is ever fetched from the network or another file.
public enum WordPictureReader {
    public static let maximumPictures = 2_000
    static let maximumXMLSize = 64 * 1024 * 1024

    public static func read(docx archive: ZipArchive) throws -> WordBody {
        let documentPath = mainDocumentPath(in: archive)
        let directory = (documentPath as NSString).deletingLastPathComponent
        let relationshipsPath = directory + "/_rels/" + (documentPath as NSString).lastPathComponent + ".rels"
        let relationships = (try? archive.contents(of: relationshipsPath, maximumSize: maximumXMLSize))
            .map { parseRelationships($0, baseDirectory: directory) } ?? [:]
        let xml = try archive.contents(of: documentPath, maximumSize: maximumXMLSize)
        return parseDocument(xml, relationships: relationships)
    }

    /// The main part named by the package relationships, usually `word/document.xml`.
    static func mainDocumentPath(in archive: ZipArchive) -> String {
        let fallback = "word/document.xml"
        guard let data = try? archive.contents(of: "_rels/.rels", maximumSize: 1024 * 1024) else { return fallback }
        let collector = RelationshipCollector(baseDirectory: "")
        let parser = XMLParser(data: data)
        parser.delegate = collector
        parser.parse()
        let path = collector.typedTargets.first { $0.type.hasSuffix("/officeDocument") }?.target
        return path.flatMap { archive.contains($0) ? $0 : nil } ?? fallback
    }

    /// Maps relationship IDs to package paths for internal image targets.
    public static func parseRelationships(_ data: Data, baseDirectory: String) -> [String: String] {
        let collector = RelationshipCollector(baseDirectory: baseDirectory)
        let parser = XMLParser(data: data)
        parser.delegate = collector
        parser.parse()
        return collector.targets
    }

    public static func parseDocument(_ data: Data, relationships: [String: String]) -> WordBody {
        let collector = BodyCollector(relationships: relationships)
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = collector
        parser.parse()
        return collector.body
    }

    /// Resolves a relationship target against the folder of the part that refers to it.
    static func resolve(_ target: String, against base: String) -> String {
        let absolute = target.hasPrefix("/")
        var components = absolute || base.isEmpty ? [] : base.split(separator: "/").map(String.init)
        for part in target.split(separator: "/") {
            switch part {
            case ".": continue
            case "..": if !components.isEmpty { components.removeLast() }
            default: components.append(String(part))
            }
        }
        return ZipArchive.normalized(components.joined(separator: "/"))
    }

    // MARK: Paragraph alignment

    /// Matches Word paragraphs to the paragraphs of the imported text. Returns, for
    /// each Word paragraph, the index of the imported paragraph it became (nil if none).
    ///
    /// The importer normally keeps paragraphs one-to-one. When counts differ (for
    /// example a text box was dropped), paragraphs with text are matched by content
    /// and the rest keep their relative order.
    public static func align(_ word: [String], to imported: [String]) -> [Int?] {
        if word.count == imported.count { return Array(0..<word.count) }
        let importedKeys = imported.map(matchKey)
        var result: [Int?] = []
        result.reserveCapacity(word.count)
        var next = 0
        for paragraph in word {
            let key = matchKey(paragraph)
            let window = next..<min(imported.count, next + 64)
            guard next < imported.count else {
                result.append(nil)
                continue
            }
            if !key.isEmpty {
                if let found = window.first(where: { importedKeys[$0] == key }) {
                    result.append(found)
                    next = found + 1
                } else {
                    // Text the importer dropped: place anything in it here, but keep the slot.
                    result.append(next)
                }
            } else {
                // An empty paragraph consumes only an empty one, so dropped text can't shift it.
                result.append(next)
                if importedKeys[next].isEmpty { next += 1 }
            }
        }
        return result
    }

    static func matchKey(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter {
            !CharacterSet.whitespacesAndNewlines.contains($0) && !CharacterSet.controlCharacters.contains($0)
                && $0 != "\u{FFFC}" && $0 != "\u{00AD}"
        }))
    }
}

// MARK: - Relationships

private final class RelationshipCollector: NSObject, XMLParserDelegate {
    let baseDirectory: String
    var targets: [String: String] = [:]
    var typedTargets: [(type: String, target: String)] = []

    init(baseDirectory: String) { self.baseDirectory = baseDirectory }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        guard elementName.hasSuffix("Relationship"), let id = attributes["Id"], let target = attributes["Target"],
              attributes["TargetMode"]?.lowercased() != "external",
              !target.contains(":") else { return }
        let path = WordPictureReader.resolve(target, against: baseDirectory)
        targets[id] = path
        typedTargets.append((attributes["Type"] ?? "", path))
    }
}

// MARK: - Document body

private final class BodyCollector: NSObject, XMLParserDelegate {
    private static let wordNamespaces: Set<String> = [
        "http://schemas.openxmlformats.org/wordprocessingml/2006/main",
        "http://purl.oclc.org/ooxml/wordprocessingml/main"
    ]
    private static let compatibilityNamespace = "http://schemas.openxmlformats.org/markup-compatibility/2006"
    private static let emuPerPoint = 12_700.0

    let relationships: [String: String]
    var body = WordBody()

    /// Paragraph being collected, or nil outside a body paragraph.
    private var text: String?
    private var paragraphIndex = 0
    /// Content Word never shows in the body flow: text boxes and compatibility fallbacks.
    private var skipDepth = 0
    private var runDepth = 0
    private var tabStopDepth = 0
    private var collectsText = false
    private var picture: PictureInProgress?
    private var pictureDepth = 0

    private struct PictureInProgress {
        var offset: Int
        var embed: String?
        var width: Double?
        var height: Double?
        var rotation = 0.0
        var flipsHorizontally = false
        var flipsVertically = false
        var crop = (0.0, 0.0, 0.0, 0.0)
        var hasTransform = false
    }

    init(relationships: [String: String]) { self.relationships = relationships }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        let isWord = Self.wordNamespaces.contains(namespaceURI ?? "")
        if (isWord && name == "txbxContent") || (namespaceURI == Self.compatibilityNamespace && name == "Fallback") {
            skipDepth += 1
            return
        }
        guard skipDepth == 0 else { return }

        if picture != nil {
            pictureDepth += 1
            readPictureDetail(name, attributes)
            return
        }

        guard isWord else { return }
        switch name {
        case "p":
            text = ""
        case "r":
            runDepth += 1
        case "tabs":
            tabStopDepth += 1
        case "t":
            collectsText = runDepth > 0
        case "tab":
            if runDepth > 0, tabStopDepth == 0 { text?.append("\t") }
        case "br", "cr":
            if runDepth > 0 { text?.append("\u{2028}") }
        case "sym", "noBreakHyphen", "softHyphen":
            if runDepth > 0 { text?.append("\u{00AD}") }
        case "drawing", "pict", "object":
            if let current = text {
                picture = PictureInProgress(offset: current.utf16.count)
                pictureDepth = 0
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let isWord = Self.wordNamespaces.contains(namespaceURI ?? "")
        if (isWord && name == "txbxContent") || (namespaceURI == Self.compatibilityNamespace && name == "Fallback") {
            skipDepth = max(0, skipDepth - 1)
            return
        }
        guard skipDepth == 0 else { return }

        if picture != nil {
            if pictureDepth > 0 {
                pictureDepth -= 1
                return
            }
            finishPicture()
            return
        }

        guard isWord else { return }
        switch name {
        case "p":
            if let current = text {
                body.paragraphs.append(current)
                paragraphIndex += 1
            }
            text = nil
        case "r":
            runDepth = max(0, runDepth - 1)
        case "tabs":
            tabStopDepth = max(0, tabStopDepth - 1)
        case "t":
            collectsText = false
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if collectsText, skipDepth == 0, picture == nil { text?.append(string) }
    }

    // MARK: Pictures

    private func readPictureDetail(_ name: String, _ attributes: [String: String]) {
        guard var current = picture else { return }
        switch name {
        case "extent" where current.width == nil:
            // DrawingML: size in EMUs.
            if let cx = attribute("cx", attributes).flatMap(Double.init),
               let cy = attribute("cy", attributes).flatMap(Double.init) {
                current.width = cx / Self.emuPerPoint
                current.height = cy / Self.emuPerPoint
            }
        case "blip" where current.embed == nil:
            // Only embedded images; `r:link` points outside the package and is never followed.
            current.embed = attribute("embed", attributes)
        case "imagedata" where current.embed == nil:
            // VML (older documents and OLE object previews).
            current.embed = attribute("id", attributes)
        case "shape" where current.width == nil:
            if let style = attributes["style"] {
                current.width = Self.cssLength("width", in: style)
                current.height = Self.cssLength("height", in: style)
                if let rotation = Self.cssValue("rotation", in: style).flatMap(Double.init) {
                    current.rotation = rotation
                }
            }
        case "xfrm" where !current.hasTransform:
            current.hasTransform = true
            current.rotation = attribute("rot", attributes).flatMap(Double.init).map { $0 / 60_000 } ?? 0
            current.flipsHorizontally = Self.isTrue(attribute("flipH", attributes))
            current.flipsVertically = Self.isTrue(attribute("flipV", attributes))
        case "srcRect":
            func fraction(_ key: String) -> Double {
                let value = (attribute(key, attributes).flatMap(Double.init) ?? 0) / 100_000
                return min(max(value, 0), 0.99)
            }
            current.crop = (fraction("l"), fraction("t"), fraction("r"), fraction("b"))
        default:
            break
        }
        picture = current
    }

    private func finishPicture() {
        defer { picture = nil }
        guard let current = picture, let id = current.embed, let path = relationships[id],
              body.pictures.count < WordPictureReader.maximumPictures else { return }
        var result = WordPicture(paragraphIndex: paragraphIndex, offset: current.offset, mediaPath: path)
        if let width = current.width, let height = current.height, width > 0, height > 0,
           width < 20_000, height < 20_000 {
            result.width = width
            result.height = height
        }
        result.rotation = current.rotation.truncatingRemainder(dividingBy: 360)
        result.flipsHorizontally = current.flipsHorizontally
        result.flipsVertically = current.flipsVertically
        let (left, top, right, bottom) = current.crop
        if left + right < 0.99, top + bottom < 0.99 {
            (result.cropLeft, result.cropTop, result.cropRight, result.cropBottom) = (left, top, right, bottom)
        }
        body.pictures.append(result)
    }

    /// Attributes may arrive qualified (`r:embed`) or not, depending on the parser.
    private func attribute(_ name: String, _ attributes: [String: String]) -> String? {
        attributes[name] ?? attributes.first { $0.key.hasSuffix(":" + name) }?.value
    }

    private static func isTrue(_ value: String?) -> Bool { value == "1" || value == "true" || value == "on" }

    static func cssValue(_ property: String, in style: String) -> String? {
        for declaration in style.split(separator: ";") {
            let parts = declaration.split(separator: ":", maxSplits: 1)
            guard parts.count == 2,
                  parts[0].trimmingCharacters(in: .whitespaces).lowercased() == property else { continue }
            return parts[1].trimmingCharacters(in: .whitespaces)
        }
        return nil
    }

    /// A CSS length in points (VML uses pt, in, cm, mm or px).
    static func cssLength(_ property: String, in style: String) -> Double? {
        guard let value = cssValue(property, in: style)?.lowercased() else { return nil }
        let units: [(String, Double)] = [("pt", 1), ("in", 72), ("cm", 72 / 2.54), ("mm", 72 / 25.4), ("px", 0.75)]
        for (suffix, factor) in units where value.hasSuffix(suffix) {
            return Double(value.dropLast(suffix.count)).map { $0 * factor }
        }
        return Double(value)
    }
}
