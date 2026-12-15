import Foundation
import ReaderCore

enum NavigationChecks {
    static func run(_ r: CheckRunner) {
        let labels = ["i", "ii", "1", "2"]
        let label: (Int) -> String? = { labels.indices.contains($0) ? labels[$0] : nil }
        r.expectEqual(PageLookup.index(for: "II", pageCount: 4, label: label), 1, "label match")
        r.expectEqual(PageLookup.index(for: "1", pageCount: 4, label: label), 2, "label beats number")
        r.expectEqual(PageLookup.index(for: "4", pageCount: 4, label: { _ in nil }), 3, "number")
        r.expectEqual(PageLookup.index(for: "5", pageCount: 4, label: { _ in nil }), nil, "out of range")
        r.expectEqual(PageLookup.index(for: " ", pageCount: 4, label: { _ in nil }), nil, "blank")

        var marks = BookmarkSet(pages: [5, 1, 1, -3])
        r.expectEqual(marks.pages, [1, 5], "init sorts, dedupes, drops negatives")
        marks.pagesInserted(at: 2, count: 3)
        r.expectEqual(marks.pages, [1, 8], "insertion shifts later pages")
        marks.pageRemoved(at: 1)
        r.expectEqual(marks.pages, [7], "removal drops and shifts")
        marks.pageMoved(from: 7, to: 0)
        r.expectEqual(marks.pages, [0], "moved page follows")
        marks.toggle(3)
        marks.pageMoved(from: 1, to: 3)
        r.expectEqual(marks.pages, [0, 2], "neighbour shifts when a page moves past it")
        marks.clamp(toPageCount: 2)
        r.expectEqual(marks.pages, [0], "clamp")

        let sections = [
            SectionMark(title: "Methods", page: 3, top: 400),
            SectionMark(title: "Intro", page: 0, top: 0),
            SectionMark(title: "Results", page: 5, top: 0)
        ]
        let at: (Int, Double) -> String? = { SectionLookup.section(atPage: $0, top: $1, in: sections)?.title }
        r.expectEqual(at(0, 10), "Intro", "section at start")
        r.expectEqual(at(3, 399), "Intro", "before a mid-page heading")
        r.expectEqual(at(3, 400), "Methods", "at a mid-page heading")
        r.expectEqual(at(4, 0), "Methods", "section spans pages")
        r.expectEqual(at(9, 0), "Results", "last section to the end")
        let late = [SectionMark(title: "Chapter 1", page: 2, top: -5)]
        r.expectEqual(SectionLookup.section(atPage: 1, top: 0, in: late)?.title, nil, "before the first section")
        r.expectEqual(late[0].top, 0, "negative top clamps to the page top")

        r.expectEqual(OutlineLabel.clean(" "), nil, "blank heading hidden")
        r.expectEqual(OutlineLabel.clean("\u{0B}\r\n\t"), nil, "control-only heading hidden")
        r.expectEqual(OutlineLabel.clean("Topology "), "Topology", "trailing space trimmed")
        r.expectEqual(OutlineLabel.clean("Part One\u{0B}Setup\r\nNotes"), "Part One Setup Notes", "breaks become spaces")
        r.expectEqual(OutlineLabel.clean(nil), nil, "missing label")

        let text = "Alpha beta ALPHA gamma álpha"
        r.expectEqual(TextSearch.ranges(of: "alpha", in: text).count, 3, "case/diacritic-insensitive search")
        r.expectEqual(TextSearch.ranges(of: "  ", in: text).count, 0, "whitespace query ignored")
        r.expectEqual(TextSearch.ranges(of: "a", in: text, limit: 2).count, 2, "match limit")
        let context = TextSearch.context(for: NSRange(location: 11, length: 5), in: text, radius: 3)
        r.expectEqual(context, "…ta ALPHA ga…", "context snippet")
    }
}
