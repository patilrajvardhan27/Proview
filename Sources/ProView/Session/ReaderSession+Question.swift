import AppKit
import PDFKit
import ReaderCore

/// Question search: highlights the passages that answer a typed question.
extension ReaderSession {
    static let answerColor = NSColor.systemGreen.withAlphaComponent(0.4)

    /// Starts answering `question`; earlier unfinished questions are cancelled. The answering
    /// passages are highlighted, and a one-line answer starting with "* " is written at the
    /// bottom of the page holding the most relevant one. When the document can't be edited,
    /// `onUnwrittenAnswer` gets the line instead.
    func ask(_ question: String, provider: AIProvider, apiKey: String, model: String,
             transport: HTTPTransport = URLSessionTransport(),
             onUnwrittenAnswer: @escaping (String) -> Void = { _ in },
             onError: @escaping (Error) -> Void) {
        cancelQuestion()
        guard let pdf = pdfView.document else { return }
        search.beginQuestion(question)
        questionTask = Task { [weak self] in
            guard let self else { return }
            do {
                let passages = await self.passages(of: pdf)
                // A question cancelled while pages were being read must not send a partial document.
                try Task.checkCancellation()
                let result = try await QuestionAnswerer(provider: provider, apiKey: apiKey, model: model,
                                                        transport: transport)
                    .respond(to: question, in: passages) { usage, answeredBy in
                        Task { @MainActor in UsageLog.shared.record(usage, provider: provider, model: answeredBy) }
                    }
                try Task.checkCancellation()
                // A newer search or question has taken over: don't write or reveal a stale answer.
                guard self.search.mode == .question, self.search.query == question,
                      self.pdfView.document === pdf else { return }
                self.search.finishQuestion(question, matches: self.matches(for: result.passages, in: pdf))
                if let line = AnswerLine.written(result.line), let first = result.passages.first {
                    if !self.writeAnswer(line, onPage: first.pageIndex, near: first.range, in: pdf) { onUnwrittenAnswer(line) }
                }
                self.revealMatch(self.search.step(forward: true))
            } catch is CancellationError {
                return
            } catch {
                self.search.failQuestion(question)
                onError(error)
            }
        }
    }

    /// Adds the answer line to the page as an undoable text annotation (not highlighted).
    /// Returns false when the document can't be edited.
    private func writeAnswer(_ line: String, onPage index: Int, near range: NSRange, in pdf: PDFDocument) -> Bool {
        guard canModify, let editor = annotationEditor, let page = pdf.page(at: index) else { return false }
        // Asking the same question again doesn't write the same line twice.
        let existing = page.annotations.contains {
            $0.userName == AnnotationFactory.answerUserName && $0.contents == line
        }
        if !existing {
            editor.add([(AnnotationFactory.answerLine(line, on: page, matching: range), page)], actionName: "Add Answer")
        }
        return true
    }

    /// Sends the document to the AI when it opens, so the first question is answered faster.
    /// Best effort: a failure here changes nothing, and the first question sends it again.
    func sendOnOpen(provider: AIProvider, apiKey: String, model: String,
                    transport: HTTPTransport = URLSessionTransport()) {
        guard let pdf = pdfView.document, canCopy, prewarmTask == nil else { return }
        let answerer = QuestionAnswerer(provider: provider, apiKey: apiKey, model: model, transport: transport)
        guard answerer.canPrewarm else { return }
        prewarmTask = Task { [weak self] in
            guard let self else { return }
            let passages = await self.passages(of: pdf)
            guard !Task.isCancelled, !passages.isEmpty, self.pdfView.document === pdf else { return }
            _ = try? await answerer.prewarm(passages) { usage, answeredBy in
                Task { @MainActor in UsageLog.shared.record(usage, provider: provider, model: answeredBy) }
            }
        }
    }

    func cancelQuestion() {
        questionTask?.cancel()
        questionTask = nil
    }

    /// Splits every page into passages, yielding between pages to stay responsive.
    private func passages(of pdf: PDFDocument) async -> [Passage] {
        if let passageCache { return passageCache }
        var result: [Passage] = []
        for index in 0..<pdf.pageCount {
            guard !Task.isCancelled else { return result }
            let text = pdf.page(at: index)?.string ?? ""
            result += PassageSegmenter.passages(pageIndex: index, text: text, startingID: result.count)
            if index % 16 == 15 { try? await Task.sleep(for: .milliseconds(1)) }
        }
        passageCache = result
        return result
    }

    private func matches(for passages: [Passage], in pdf: PDFDocument) -> [DocumentSearch.Match] {
        passages.compactMap { passage in
            guard let page = pdf.page(at: passage.pageIndex),
                  let selection = page.selection(for: passage.range) else { return nil }
            selection.color = Self.answerColor
            return DocumentSearch.Match(selection: selection, pageIndex: passage.pageIndex, context: passage.text)
        }
    }
}
