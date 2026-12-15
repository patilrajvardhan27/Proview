import Foundation

/// Runs reversible changes and registers their inverse with an undo manager.
/// Redo is supported automatically because each inverse re-registers its opposite.
final class UndoRecorder {
    private let undoManager: () -> UndoManager?
    private let didChange: () -> Void

    init(undoManager: @escaping () -> UndoManager?, didChange: @escaping () -> Void) {
        self.undoManager = undoManager
        self.didChange = didChange
    }

    func perform(_ name: String, change: @escaping () -> Void, inverse: @escaping () -> Void) {
        change()
        if let manager = undoManager() {
            manager.registerUndo(withTarget: self) { recorder in
                recorder.perform(name, change: inverse, inverse: change)
            }
            manager.setActionName(name)
        }
        didChange()
    }

    /// Makes a change that isn't part of the document (and so isn't undoable and doesn't mark
    /// the document as edited), refreshing the views like any other change.
    func apply(_ change: () -> Void) {
        change()
        didChange()
    }
}
