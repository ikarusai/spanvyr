import AppKit
import SwiftUI

private final class StudioNoteView:NSTextView {
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
}

/// Plain text only. Tab leaves the annotation and ends its grouped document edit.
struct AnnotationEditor: NSViewRepresentable {
    let text:String
    @Binding var editing:Bool
    var change:(String)->Void
    var finish:()->Void
    let endRequest: UUID
    @Environment(\.studioScale) private var scale
    @Environment(\.isEnabled) private var enabled
    @MainActor final class Coordinator:NSObject,NSTextViewDelegate {
        var owner:AnnotationEditor
        init(_ owner:AnnotationEditor) { self.owner = owner }
        func textDidChange(_ notification:Notification) {
            if let editor = notification.object as? NSTextView {
                owner.change(editor.string)
            }
        }
        func textDidBeginEditing(_ notification:Notification) { owner.editing = true }
        func textDidEndEditing(_ notification:Notification) { owner.editing = false; owner.finish() }
        func textView(_ textView:NSTextView,doCommandBy selector:Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertTab(_:)): textView.window?.selectNextKeyView(textView)
            case #selector(NSResponder.insertBacktab(_:)): textView.window?.selectPreviousKeyView(textView)
            case #selector(NSResponder.cancelOperation(_:)): textView.window?.makeFirstResponder(nil)
            default: return false
            }
            return true
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context:Context) -> NSScrollView {
        let scroll = NSScrollView(frame:NSRect(x:0,y:0,width:235,height:90))
        let note = StudioNoteView(frame:scroll.contentView.bounds)
        note.minSize = NSSize(width:0,height:20)
        note.maxSize = NSSize(width:10000,height:1000000)
        note.isHorizontallyResizable = false
        note.isVerticallyResizable = true
        note.autoresizingMask = [.width]
        note.textContainer?.containerSize = NSSize(width:235,height:1000000)
        note.textContainer?.widthTracksTextView = true
        scroll.documentView = note
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        if let editor = scroll.documentView as? NSTextView {
            editor.isRichText = false
            editor.importsGraphics = false
            editor.drawsBackground = false
            editor.isAutomaticLinkDetectionEnabled = false
            editor.isAutomaticQuoteSubstitutionEnabled = false
            editor.isAutomaticDashSubstitutionEnabled = false
            editor.isAutomaticTextReplacementEnabled = false
            editor.usesFontPanel = false
            editor.textContainerInset = NSSize(width:1,height:2)
            editor.setAccessibilityLabel("Project annotation")
            editor.setAccessibilityHelp("Appears on the drawing and in the report. Tab or Escape ends this edit.")
            editor.delegate = context.coordinator
        }
        return scroll
    }
    func updateNSView(_ scroll:NSScrollView,context:Context) {
        let coordinator = context.coordinator
        let end = endRequest != coordinator.owner.endRequest
        coordinator.owner = self
        guard let editor = scroll.documentView as? NSTextView else { return }
        editor.isEditable = enabled
        let font = NSFont.systemFont(ofSize:13*scale)
        if editor.font != font { editor.font = font }
        editor.textColor = .labelColor
        if editor.string != text { editor.string = text }
        if end && editor.window?.firstResponder === editor {
            Task { @MainActor [weak editor] in
                if let editor, editor.window?.firstResponder === editor { editor.window?.makeFirstResponder(nil) }
            }
        }
    }
    static func dismantleNSView(_ scroll:NSScrollView,coordinator:Coordinator) {
        (scroll.documentView as? NSTextView)?.delegate = nil
    }
}
