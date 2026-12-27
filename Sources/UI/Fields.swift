import SwiftUI

/// Explicit commit values, labelled units and small-step alternatives to numeric typing.
struct NumberRow: View {
    @Environment(\.colorScheme) private var scheme
    @State private var focused = false
    @State private var problem = false

    @Environment(\.studioScale) private var scale
    let title: String
    let value: Double
    let unit: String
    let increment: Double
    let commit: (Double) -> Void

    init(_ title: String, _ value: Double, _ unit: String = "mm", by step: Double = 1, set: @escaping (Double) -> Void) {
        self.title = title
        self.value = value
        self.unit = unit
        self.increment = step
        self.commit = set
    }

    private var rendered: String { entryLabel(value) }
    private func done(_ draft: String) {
        guard let n = unit == "mm" ? parseDimension(draft) : parseEntry(draft) else { problem = true; return }
        problem = false
        if n != value { commit(n) }
    }
    private func step(_ sign: Double) {
        problem = false
        let n = value + sign * increment
        commit(Double(entryLabel(n)) ?? n)
    }

    var body: some View {
        let ink = Ink(scheme)
        let expanded = Double(rendered.count) * 7.8 * scale > (unit.isEmpty ? 88 : 66)
        let layout = expanded ? AnyLayout(VStackLayout(alignment:.leading,spacing:4)) : AnyLayout(HStackLayout(spacing:6))
        VStack(alignment: .trailing, spacing: 3) {
            layout {
                Text(title).fontUI(12.5).foregroundStyle(ink.muted).fixedSize(horizontal: false, vertical: true)
                if !expanded { Spacer(minLength: 0) }
                HStack(spacing: 4) {
                    input
                    if !unit.isEmpty {
                        Text(unit).fontUI(11.5).foregroundStyle(ink.muted).frame(minWidth: 21, alignment: .leading)
                            .fixedSize().accessibilityHidden(true)
                    }
                    VStack(spacing: 0) {
                        arrow(up: true)
                        arrow(up: false)
                    }.padding(.trailing, 1)
                }
                .padding(.leading, 8).frame(width: expanded ? nil : (unit.count > 4 ? 152 : 135), height: 30)
                .frame(maxWidth:expanded ? .infinity : nil)
                .background(ink.field, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(problem ? ink.red : focused ? ink.accent : ink.edge, lineWidth: focused ? 1.4 : 0.6))
            }
            if problem {
                Hint(unit == "mm" ? "Use a number in mm, or enter a length such as 2 cm, 0.1 m or 1/4 in." : "Enter a decimal value without units.", warning:true)
            }
        }
    }

    private var input: some View {
        StudioInput(label: spokenQuantity(title,unit), value: rendered, commit: done, focus: { active in
            focused = active
            if active { problem = false }
        }).help(unit == "mm" ? "Accepts mm, cm, m and inches, including 1/4 in" : spokenQuantity(title,unit))
    }

    private func arrow(up: Bool) -> some View {
        Button { step(up ? 1 : -1) } label: {
            Image(systemName: up ? "chevron.up" : "chevron.down")
                .font(.system(size: 8, weight: .bold))
                .frame(width: 22, height: 15).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel((up ? "Increase " : "Decrease ") + title)
        .accessibilityValue(rendered + " " + unit)
        .help((up ? "Increase " : "Decrease ") + title + " by \(number(increment)) " + unit)
    }
}

struct EditText: View {
    @Environment(\.colorScheme) private var scheme
    let title, value: String
    let commit: (String) -> Void
    @State private var focused = false

    init(_ title: String, _ value: String, commit: @escaping (String) -> Void) {
        self.title = title
        self.value = value
        self.commit = commit
    }

    var body: some View {
        StudioInput(label:title,value:value,placeholder:title,numeric:false,commit:{ input in
            let text = input.trimmingCharacters(in:.whitespacesAndNewlines)
            if text != value { commit(text) }
        },focus:{ focused = $0 })
        .padding(.horizontal, 9).frame(minHeight: 31)
        .background(Ink(scheme).field, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(focused ? Ink(scheme).accent : Color.clear))
    }
}

struct ChoiceRow<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }
    var body: some View {
        HStack(spacing: 5) {
            Text(title).fontUI(12.5).foregroundStyle(Ink(scheme).muted)
            Spacer(minLength: 0)
            content.labelsHidden().frame(width: 137).controlSize(.regular)
        }.frame(minHeight: 28)
    }
}
