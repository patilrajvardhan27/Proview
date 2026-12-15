import AppKit
import ReaderCore

/// Find menu commands and the key checks and send-on-open for question search.
extension DocumentWindowController {
    @objc func askQuestion(_ sender: Any?) {
        toolbarController?.setSearchMode(.question)
        focusSearch(sender)
    }

    @objc func findWords(_ sender: Any?) {
        toolbarController?.setSearchMode(.words)
        focusSearch(sender)
    }

    /// With a saved key and the setting on, sends the document to the chosen AI as soon as it
    /// opens (or is unlocked), with no prompt. Documents that forbid copying are never sent.
    func sendDocumentOnOpen() {
        guard AppPreferences.sendsDocumentsOnOpen, session.canCopy, session.pageCount > 0 else { return }
        let provider = AppPreferences.questionProvider
        guard KeychainStore.hasKey(for: provider), let key = KeychainStore.loadKey(for: provider, automatic: true) else { return }
        let chosen = AppPreferences.questionModel(for: provider)
        session.sendOnOpen(provider: provider, apiKey: key, model: chosen.isEmpty ? provider.defaultModel : chosen)
    }

    /// Answers a question, after checking permissions and the API key. With a key saved,
    /// the question goes straight to the chosen AI: there is no confirmation step.
    func ask(_ question: String) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            session.cancelQuestion()
            session.search.clear()
            return
        }
        run { [self] in
            guard session.canCopy else {
                throw MessagesError.rejected("this document’s permissions do not allow its text to be copied or sent.")
            }
            let provider = AppPreferences.questionProvider
            let chosen = AppPreferences.questionModel(for: provider)
            let model = chosen.isEmpty ? provider.defaultModel : chosen
            guard let key = KeychainStore.loadKey(for: provider) else {
                if await Prompts.confirm("Add a \(provider.title) API key to ask questions",
                                         "Question search is set to use \(provider.title). Add your \(provider.company) "
                                             + "API key in Settings, or choose a platform you have a key for.",
                                         confirm: "Open Settings", style: .informational, in: window) {
                    SettingsWindowController.shared.showQuestionSearch(nil)
                }
                return
            }
            split.isSidebarCollapsed = false
            if split.sidebar.current != .search { split.sidebar.show(.search) }
            SearchHistory.shared.record(.question, trimmed, in: readerDocument?.displayName ?? "Document")
            session.ask(trimmed, provider: provider, apiKey: key, model: model, onUnwrittenAnswer: { [weak self] line in
                Task {
                    await Prompts.inform("Answer", line + "\n\nThis document can’t be edited, so the answer "
                                         + "wasn’t added to the page.", in: self?.window)
                }
            }) { [weak self] error in
                Task { await Prompts.show(error, in: self?.window) }
            }
        }
    }
}
