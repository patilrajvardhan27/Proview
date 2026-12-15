import AppKit

/// Enables, disables and checks menu items and toolbar buttons from one rule set.
extension DocumentWindowController: NSMenuItemValidation, NSToolbarItemValidation {
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard let action = item.action else { return false }
        item.state = isChecked(action, tag: item.tag) ? .on : .off
        if let title = dynamicTitle(for: action) { item.title = title }
        return isEnabled(action, tag: item.tag)
    }

    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        guard let action = item.action else { return true }
        return isEnabled(action, tag: item.tag)
    }

    private func isEnabled(_ action: Selector, tag: Int) -> Bool {
        let hasPages = session.pageCount > 0
        let current = session.currentPageIndex
        switch action {
        case #selector(showPreviousPage(_:)), #selector(showFirstPage(_:)): return pdfView.canGoToPreviousPage
        case #selector(showNextPage(_:)), #selector(showLastPage(_:)): return pdfView.canGoToNextPage
        case #selector(navigateBack(_:)): return pdfView.canGoBack
        case #selector(navigateForward(_:)): return pdfView.canGoForward
        case #selector(zoomInDocument(_:)): return hasPages && pdfView.canZoomIn
        case #selector(zoomOutDocument(_:)): return hasPages && pdfView.canZoomOut
        case #selector(findNextMatch(_:)), #selector(findPreviousMatch(_:)): return !session.search.matches.isEmpty
        case #selector(selectAnnotationTool(_:)), #selector(selectAnnotationColor(_:)),
             #selector(rotatePageLeft(_:)), #selector(rotatePageRight(_:)),
             #selector(insertBlankPage(_:)), #selector(insertPagesFromFile(_:)),
             #selector(extractPages(_:)), #selector(exportWithPassword(_:)):
            return hasPages && session.canModify
        case #selector(deleteSelectedAnnotation(_:)): return session.canModify && pdfView.interaction.hasSelection
        case #selector(deleteCurrentPage(_:)): return session.canModify && session.pageCount > 1
        case #selector(movePageUp(_:)): return session.canModify && current > 0
        case #selector(movePageDown(_:)): return session.canModify && current < session.pageCount - 1
        case #selector(exportPageImage(_:)), #selector(exportText(_:)), #selector(askQuestion(_:)):
            return hasPages && session.canCopy
        case #selector(findWords(_:)): return hasPages
        case #selector(toggleDisplayOption(_:)):
            return hasPages && (DisplayOption(rawValue: tag)?.isAvailable(in: pdfView) ?? false)
        case #selector(readAloud(_:)): return hasPages && session.canSpeak
        case #selector(stopReading(_:)): return SpeechReader.shared.isSpeaking
        case #selector(unlockForEditing(_:)): return session.canRequestOwnerAccess
        case #selector(showDocumentInfo(_:)): return !session.isLocked
        case #selector(focusSearch(_:)), #selector(goToPage(_:)), #selector(toggleBookmark(_:)),
             #selector(zoomToActualSize(_:)), #selector(zoomToFit(_:)), #selector(zoomToFitWidth(_:)),
             #selector(setDisplayLayout(_:)),
             #selector(setReadingAppearance(_:)), #selector(toggleSlideshow(_:)):
            return hasPages
        default:
            return true
        }
    }

    private func isChecked(_ action: Selector, tag: Int) -> Bool {
        switch action {
        case #selector(setDisplayLayout(_:)): return DisplayLayout(mode: pdfView.displayMode).rawValue == tag
        case #selector(toggleDisplayOption(_:)): return DisplayOption(rawValue: tag)?.isOn(in: pdfView) ?? false
        case #selector(setReadingAppearance(_:)): return session.appearance.rawValue == tag
        case #selector(selectAnnotationTool(_:)): return session.tool.rawValue == tag
        case #selector(selectAnnotationColor(_:)): return session.color.rawValue == tag
        case #selector(showSidebarPane(_:)): return !split.isSidebarCollapsed && split.sidebar.current.rawValue == tag
        default: return false
        }
    }

    private func dynamicTitle(for action: Selector) -> String? {
        switch action {
        case #selector(toggleBookmark(_:)): return session.isCurrentPageBookmarked ? "Remove Bookmark" : "Add Bookmark"
        case #selector(toggleSlideshow(_:)): return slideshow == nil ? "Slideshow" : "Stop Slideshow"
        default: return nil
        }
    }
}
