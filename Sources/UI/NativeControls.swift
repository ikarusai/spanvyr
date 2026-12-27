import SwiftUI
import AppKit

/// Short units remain on screen. Text editors also name the quantity and unit at the AppKit cell level.
func spokenQuantity(_ name:String, _ unit:String) -> String {
    let words:String
    switch unit {
    case "mm": words = "millimetres"
    case "g": words = "grams"
    case "kg/m³": words = "kilograms per cubic metre"
    case "GPa": words = "gigapascals"
    case "MPa": words = "megapascals"
    case "N": words = "newtons"
    case "N/m": words = "newtons per metre"
    case "N/mm": words = "newtons per millimetre"
    case "N·m": words = "newton metres"
    case "°": words = "degrees"
    case "%": words = "percent"
    case "pt": words = "points"
    case "×": return name + " multiplier"
    case "": return name
    default: words = unit
    }
    return name + " in " + words
}

/// A single-line editor with explicit commit, optional live updates, and Escape to restore the original value.
/// The visible field, editor, and accessibility cell use the same name, including after selection changes.
struct StudioInput: NSViewRepresentable {
    let label, value: String
    var placeholder = ""
    var numeric = true
    var live: ((String) -> Void)?
    var commit: ((String) -> Void)?
    var focus: ((Bool) -> Void)?
    @Environment(\.studioScale) private var scale
    @Environment(\.isEnabled) private var enabled

    @MainActor final class Coordinator: NSObject, NSTextFieldDelegate {
        var owner: StudioInput
        var original: String?
        init(_ owner:StudioInput) { self.owner = owner }
        func controlTextDidBeginEditing(_ note:Notification) {
            original = owner.value
            owner.focus?(true)
        }
        func controlTextDidChange(_ note:Notification) {
            if let field = note.object as? NSTextField {
                owner.live?(field.stringValue)
            }
        }
        func controlTextDidEndEditing(_ note:Notification) {
            guard let field = note.object as? NSTextField else { return }
            let edit = field.stringValue, was = original
            original = nil
            owner.focus?(false)
            // Reflect only accepted model state. Validation can reject a commit or defer it to the CAD worker.
            if owner.live == nil { field.stringValue = owner.value }
            if let was, was != edit { owner.commit?(edit) }
        }
        func control(_ control:NSControl, textView:NSTextView, doCommandBy command:Selector) -> Bool {
            guard let field = control as? NSTextField else { return false }
            // The default Return handler selects the old string again before SwiftUI
            // can install the accepted value. End this field's edit exactly once.
            if command == #selector(NSResponder.insertNewline(_:)), owner.live == nil {
                return field.window?.makeFirstResponder(nil) == true
            }
            guard command == #selector(NSResponder.cancelOperation(_:)) else { return false }
            let restore = original ?? owner.value
            original = nil
            field.abortEditing()
            field.stringValue = restore
            owner.focus?(false)
            if owner.value != restore { owner.live?(restore) }
            field.window?.makeFirstResponder(nil)
            return true
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context:Context) -> NSTextField {
        let field = NSTextField()
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.usesSingleLineMode = true
        field.lineBreakMode = .byClipping
        field.cell?.isScrollable = true
        field.delegate = context.coordinator
        field.setContentCompressionResistancePriority(.defaultLow, for:.horizontal)
        field.setContentHuggingPriority(.defaultLow, for:.horizontal)
        return field
    }
    func updateNSView(_ field:NSTextField, context:Context) {
        let agent = context.coordinator
        agent.owner = self
        field.isEnabled = enabled
        let font = numeric ? NSFont.monospacedSystemFont(ofSize:12.5 * scale, weight:.medium)
                           : NSFont.systemFont(ofSize:13 * scale, weight:.medium)
        if field.font != font { field.font = font }
        field.textColor = enabled ? .labelColor : .disabledControlTextColor
        field.alignment = numeric ? .right : .left
        field.placeholderString = placeholder
        field.setAccessibilityLabel(label)
        field.cell?.setAccessibilityLabel(label)
        let hint = live == nil ? "Return applies the edit. Escape restores the previous value." : "Escape restores the previous value."
        field.setAccessibilityHelp(hint)
        field.cell?.setAccessibilityHelp(hint)
        if numeric { field.toolTip = label + (value.isEmpty ? "" : " · " + value) }
        if (agent.original == nil || live != nil), field.stringValue != value {
            field.stringValue = value
        }
    }
    func sizeThatFits(_ proposal:ProposedViewSize, nsView:NSTextField, context:Context) -> CGSize? {
        CGSize(width:proposal.width ?? 80, height:ceil(16*scale)+2)
    }
    static func dismantleNSView(_ field:NSTextField, coordinator:Coordinator) {
        field.delegate = nil
        field.abortEditing()
    }
}

/// macOS exposes sliders through their cells. Retain the real slider role, keyboard response
/// and precise value description when the control sits in a SwiftUI scroll view.
@MainActor final class IncrementSlider: NSSlider {
    var increment = 0.01
    var onEnd: (() -> Void)?
    private(set) var tracking = false
    override var acceptsFirstResponder:Bool { isEnabled }

    override func mouseDown(with event:NSEvent) {
        guard isEnabled else { return }
        window?.makeFirstResponder(self)
        tracking = true
        defer { tracking = false; onEnd?() }
        super.mouseDown(with:event)
    }
    @discardableResult func move(_ count:Double) -> Bool {
        guard isEnabled else { return false }
        let next = (minValue + (((doubleValue-minValue)/increment).rounded()+count)*increment).clamped(minValue,maxValue)
        guard abs(next-doubleValue) > increment*1e-9 else { return false }
        doubleValue = next
        return sendAction(action,to:target)
    }
    override func keyDown(with event:NSEvent) {
        if !event.modifierFlags.intersection([.command,.control]).isEmpty { super.keyDown(with:event); return }
        let steps = event.modifierFlags.contains(.shift) ? 10.0 : 1.0
        switch event.keyCode {
        case 123,125: move(-steps)
        case 124,126: move(steps)
        default: super.keyDown(with:event)
        }
    }
    override func accessibilityPerformIncrement() -> Bool { move(1) }
    override func accessibilityPerformDecrement() -> Bool { move(-1) }
}

struct StudioSlider: NSViewRepresentable {
    let label: String
    let value: Double
    var maximum = 1.0
    var step = 0.01
    var detail = ""
    var end: (() -> Void)?
    let set: (Double) -> Void
    @Environment(\.isEnabled) private var enabled
    @MainActor final class Coordinator: NSObject {
        var owner: StudioSlider
        init(_ owner:StudioSlider) { self.owner = owner }
        @objc func change(_ slider:IncrementSlider) {
            let n = ((slider.doubleValue/owner.step).rounded()*owner.step).clamped(0,owner.maximum)
            slider.doubleValue = n
            owner.set(n)
            if !slider.tracking { owner.end?() }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context:Context) -> IncrementSlider {
        let slider = IncrementSlider(frame:.zero)
        slider.minValue = 0
        slider.isVertical = false
        slider.isContinuous = true
        slider.target = context.coordinator
        slider.action = #selector(Coordinator.change(_:))
        slider.setContentHuggingPriority(.defaultLow,for:.horizontal)
        return slider
    }
    func updateNSView(_ slider:IncrementSlider,context:Context) {
        context.coordinator.owner = self
        slider.maxValue = maximum
        slider.increment = step
        slider.onEnd = end
        slider.isEnabled = enabled
        if !slider.tracking { slider.doubleValue = value }
        let text = number(value*100,places:1) + " percent" + (detail.isEmpty ? "" : ", " + detail)
        let help = "Arrow keys change by " + number(step*100,places:2) + (step==0.01 ? " percentage point." : " percentage points.") + " Hold Shift for larger steps."
        slider.setAccessibilityLabel(label)
        slider.cell?.setAccessibilityLabel(label)
        slider.setAccessibilityValueDescription(text)
        slider.cell?.setAccessibilityValueDescription(text)
        slider.setAccessibilityHelp(help)
        slider.cell?.setAccessibilityHelp(help)
    }
    func sizeThatFits(_ proposal:ProposedViewSize,nsView:IncrementSlider,context:Context) -> CGSize? {
        CGSize(width:proposal.width ?? 120,height:22)
    }
}

/// A named, keyboard-operable pop-up in a dense inspector. Value identity is independent of display strings.
struct StudioChoice<Value:Equatable>: NSViewRepresentable {
    let label:String
    let selection:Value
    let options:[(Value,String)]
    let set:(Value)->Void
    @Environment(\.isEnabled) private var enabled
    @Environment(\.studioScale) private var scale
    @MainActor final class Coordinator:NSObject {
        var owner:StudioChoice
        init(_ owner:StudioChoice) { self.owner = owner }
        @objc func choose(_ sender:NSPopUpButton) {
            let index = sender.indexOfSelectedItem
            guard owner.options.indices.contains(index) else { return }
            let value = owner.options[index].0
            if value != owner.selection { owner.set(value) }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context:Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame:.zero,pullsDown:false)
        button.autoenablesItems = false
        button.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        button.target = context.coordinator
        button.action = #selector(Coordinator.choose(_:))
        return button
    }
    func updateNSView(_ button:NSPopUpButton,context:Context) {
        context.coordinator.owner = self
        let names = options.map { $0.1 }
        if button.itemTitles != names {
            button.removeAllItems()
            for title in names { button.menu?.addItem(withTitle:title,action:nil,keyEquivalent:"") }
        }
        button.selectItem(at:options.firstIndex { $0.0 == selection } ?? -1)
        button.isEnabled = enabled && !options.isEmpty
        button.font = NSFont.systemFont(ofSize:12.5*scale)
        button.setAccessibilityLabel(label)
        button.cell?.setAccessibilityLabel(label)
        button.toolTip = label + " · " + (button.titleOfSelectedItem ?? "Choose")
    }
    func sizeThatFits(_ proposal:ProposedViewSize,nsView:NSPopUpButton,context:Context) -> CGSize? {
        CGSize(width:proposal.width ?? 137,height:max(26,ceil(23*scale)))
    }
}

/// A bounded counter exposes a separate labelled action in each direction and its current value.
struct StudioCounter:View {
    let name:String
    let value:Int
    let range:ClosedRange<Int>
    var unit = ""
    var step = 1
    let set:(Int)->Void
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let current = String(value) + (unit.isEmpty ? "" : " "+unit)
        let quantity = spokenQuantity(name,unit)
        HStack(spacing:6) {
            Text(name).fontUI(12.5,.medium)
            HStack(spacing:1) {
                Tool("Decrease "+quantity,"minus") { set(max(range.lowerBound,value-step)) }
                    .accessibilityValue(current).disabled(value<=range.lowerBound)
                Text(current).fontUI(12.5,.semibold).monospacedDigit().frame(minWidth:unit.isEmpty ? 32 : 55)
                Tool("Increase "+quantity,"plus") { set(min(range.upperBound,value+step)) }
                    .accessibilityValue(current).disabled(value>=range.upperBound)
            }.background(Ink(scheme).field,in:RoundedRectangle(cornerRadius:7))
        }.accessibilityElement(children:.contain).accessibilityLabel(quantity)
    }
}
