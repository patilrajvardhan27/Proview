import PDFKit

/// Page layout choices exposed in the View menu and toolbar.
enum DisplayLayout: Int, CaseIterable {
    case single, singleContinuous, twoUp, twoUpContinuous

    var title: String {
        switch self {
        case .single: return "Single Page"
        case .singleContinuous: return "Continuous Scroll"
        case .twoUp: return "Two Pages"
        case .twoUpContinuous: return "Two Pages Continuous"
        }
    }

    var mode: PDFDisplayMode {
        switch self {
        case .single: return .singlePage
        case .singleContinuous: return .singlePageContinuous
        case .twoUp: return .twoUp
        case .twoUpContinuous: return .twoUpContinuous
        }
    }

    var showsTwoPages: Bool { self == .twoUp || self == .twoUpContinuous }

    init(mode: PDFDisplayMode) {
        self = Self.allCases.first { $0.mode == mode } ?? .singleContinuous
    }
}

/// On/off display options shown under the layouts.
enum DisplayOption: Int, CaseIterable {
    /// Shows the first page on its own, like a book's cover; only meaningful with two pages side by side.
    case bookMode
    case pageBreaks

    var title: String {
        switch self {
        case .bookMode: return "Book Mode (Cover Alone)"
        case .pageBreaks: return "Page Gaps"
        }
    }

    func isOn(in view: PDFView) -> Bool {
        switch self {
        case .bookMode: return view.displaysAsBook
        case .pageBreaks: return view.displaysPageBreaks
        }
    }

    /// Book mode changes nothing unless two pages are shown side by side.
    func isAvailable(in view: PDFView) -> Bool {
        switch self {
        case .bookMode: return DisplayLayout(mode: view.displayMode).showsTwoPages
        case .pageBreaks: return true
        }
    }

    func toggle(in view: PDFView) {
        let enable = !isOn(in: view)
        switch self {
        case .bookMode: view.displaysAsBook = enable
        case .pageBreaks: view.displaysPageBreaks = enable
        }
    }
}
