import AppKit
import Observation

/// Draft changes use the AppKit field editor's own undo stack. Once editing ends,
/// the menu and toolbar both return to the document's committed snapshot history.
@MainActor @Observable final class EditCommands {
    @ObservationIgnored private weak var field: NSTextField?
    private var textUndo: Bool?
    private var textRedo: Bool?

    private var editor: NSTextView? {
        guard let field, let editor = field.currentEditor() as? NSTextView,
              field.window?.firstResponder === editor, editor.isFieldEditor else { return nil }
        return editor
    }

    func changed(_ object: Any?) {
        guard let input = object as? NSTextField else { return }
        field = input
        // AppKit closes the text undo group after the editing notification.
        Task { @MainActor [weak self] in self?.sync() }
    }

    func ended(_ object: Any?) {
        guard let input = object as? NSTextField, field === input else { return }
        field = nil
        Task { @MainActor [weak self] in self?.sync() }
    }

    private func sync() {
        let current = editor
        textUndo = current.map { $0.undoManager?.canUndo == true }
        textRedo = current.map { $0.undoManager?.canRedo == true }
    }

    func available(_ store: StudioStore, redo: Bool = false) -> Bool {
        guard store.busy == nil else { return false }
        let text = redo ? textRedo : textUndo
        if let text, editor != nil { return text }
        return redo ? store.history.canRedo : store.history.canUndo
    }

    func perform(_ store: StudioStore, redo: Bool = false) {
        guard store.busy == nil else { return }
        if let editor {
            if redo { editor.undoManager?.redo() }
            else { editor.undoManager?.undo() }
            sync()
            return
        }
        if redo { store.redo() }
        else { store.undo() }
    }
}
