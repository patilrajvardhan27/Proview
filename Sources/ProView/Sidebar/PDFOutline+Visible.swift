import PDFKit
import ReaderCore

extension PDFOutline {
    /// The title cleaned for display, or nil for an entry with no visible text.
    var displayLabel: String? { OutlineLabel.clean(label) }

    /// Children to show: an entry with a blank title is left out and its own
    /// children take its place, so nothing under it is lost.
    var visibleChildren: [PDFOutline] {
        (0..<numberOfChildren).compactMap { child(at: $0) }.flatMap { item in
            item.displayLabel == nil ? item.visibleChildren : [item]
        }
    }
}

extension PDFOutline {
    /// Where the entry points: its page, and how far down that page in points (0 is the top).
    var start: (page: PDFPage, top: Double)? {
        let destination = destination ?? (action as? PDFActionGoTo)?.destination
        guard let destination, let page = destination.page else { return nil }
        let y = destination.point.y
        // Destinations without a position point at the top of their page.
        let unspecified = y >= CGFloat(kPDFDestinationUnspecifiedValue) || y.isNaN
        return (page, unspecified ? 0 : page.bounds(for: .cropBox).maxY - y)
    }
}
