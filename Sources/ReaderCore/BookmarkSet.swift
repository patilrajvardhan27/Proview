import Foundation

/// Page bookmarks that stay attached to the right pages as pages are inserted or removed.
public struct BookmarkSet: Codable, Equatable, Sendable {
    public private(set) var pages: [Int]

    public init(pages: [Int] = []) {
        self.pages = Array(Set(pages.filter { $0 >= 0 })).sorted()
    }

    public func contains(_ page: Int) -> Bool { pages.contains(page) }

    public mutating func toggle(_ page: Int) {
        if let index = pages.firstIndex(of: page) {
            pages.remove(at: index)
        } else {
            pages.append(page)
            pages.sort()
        }
    }

    /// Shifts bookmarks after `count` pages were inserted at `index`.
    public mutating func pagesInserted(at index: Int, count: Int) {
        pages = pages.map { $0 >= index ? $0 + count : $0 }
    }

    /// Drops the bookmark on a removed page and shifts the ones after it.
    public mutating func pageRemoved(at index: Int) {
        pages = pages.compactMap { page in
            if page == index { return nil }
            return page > index ? page - 1 : page
        }
    }

    /// Keeps bookmarks consistent when a page moves from one index to another.
    public mutating func pageMoved(from source: Int, to destination: Int) {
        pages = pages.map { page in
            if page == source { return destination }
            if source < destination, (source + 1...destination).contains(page) { return page - 1 }
            if destination < source, (destination..<source).contains(page) { return page + 1 }
            return page
        }.sorted()
    }

    /// Removes bookmarks that point past the end of the document.
    public mutating func clamp(toPageCount count: Int) {
        pages = pages.filter { $0 < count }
    }
}
