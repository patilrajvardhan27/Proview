import Foundation

/// Decides how high above the bottom of a page the "* answer" line goes, so it doesn't
/// cover a footer (page numbers, running footers, rules, logos).
///
/// Works from which rows of the page have ink, measured in points from the page's bottom
/// edge (`ink[0]` is the bottom row), as drawn without annotations.
public enum AnswerPlacement {
    /// Never closer to the page edge than this.
    public static let edge = 10
    /// Clear space kept above and below the line.
    public static let padding = 4
    /// Ink at least this far apart belongs to different blocks (footer vs body text).
    public static let blockGap = 12
    /// A block that ends within this share of the page height, from the bottom, is a footer.
    public static let footerZone = 0.12

    /// The distance from the page's bottom edge to the bottom of the answer line.
    /// - Parameters:
    ///   - ink: one flag per point-high row, bottom first; true where anything is drawn.
    ///   - lineHeight: the answer line's height in points.
    public static func bottom(ink: [Bool], lineHeight: Int) -> Int {
        let need = lineHeight + padding * 2
        guard let lowest = ink.indices.first(where: { ink[$0] }) else { return edge }

        // The block of ink at the bottom: rows of ink closer together than `blockGap`.
        var blockTop = lowest
        var row = lowest + 1
        while row < ink.count, row - blockTop < blockGap {
            if ink[row] { blockTop = row }
            row += 1
        }
        let isFooter = Double(blockTop) <= Double(ink.count) * footerZone

        guard isFooter else {
            // No footer: the bottom of the page is free up to the body text.
            return edge
        }
        // Footer: prefer the clear space just above it.
        let nextInk = ink.indices.dropFirst(blockTop + 1).first(where: { ink[$0] }) ?? ink.count
        if nextInk - (blockTop + 1) >= need {
            return blockTop + 1 + padding
        }
        // Otherwise below the footer, at the bottom edge. If even that space is too small,
        // this is still the least intrusive spot.
        return edge
    }
}
