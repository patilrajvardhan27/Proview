import Foundation

/// Where a section of the table of contents starts.
public struct SectionMark: Equatable, Sendable {
    public let title: String
    /// Zero-based page index.
    public let page: Int
    /// Distance from the top of the page, in points; 0 is the top edge.
    public let top: Double

    public init(title: String, page: Int, top: Double) {
        self.title = title
        self.page = page
        self.top = max(0, top)
    }
}

/// Finds which section a reading position falls in.
public enum SectionLookup {
    /// The section that starts last at or before `page`/`top`, or nil before the first section.
    /// `marks` may be in any order; of two at the same spot the later one in the list wins.
    public static func section(atPage page: Int, top: Double, in marks: [SectionMark]) -> SectionMark? {
        var best: SectionMark?
        for mark in marks where (mark.page, mark.top) <= (page, top) {
            if let current = best, (mark.page, mark.top) < (current.page, current.top) { continue }
            best = mark
        }
        return best
    }
}
