import SwiftUI
import UniformTypeIdentifiers

struct LinkedDimension: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let label:String
    let link:ParameterLink
    let mm:Double
    var body:some View {
        let i = Ink(scheme)
        let display = entryLabel(mm)
        let hint = "\(label) = \(link.expression) · Open Parameters"
        let description = "\(display) millimetres, \(link.expression)"
        let editLabel = "Edit linked \(label)"
        Button { store.workspace = .parameters } label: {
            HStack(spacing:6) {
                Text(label).fontUI(12.5).foregroundStyle(i.muted)
                Spacer(minLength:3)
                HStack(spacing:6) {
                    Image(systemName:"function").fontUI(13,.semibold)
                    Text(display+" mm").fontUI(12.5,.medium,mono:true).lineLimit(1).minimumScaleFactor(0.72)
                    Spacer(minLength:0)
                    Image(systemName:"chevron.right").fontUI(9,.semibold)
                }.padding(.horizontal,8).frame(width:135,height:30).foregroundStyle(i.accent)
                    .background(i.selected,in:RoundedRectangle(cornerRadius:6))
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).help(hint)
            .accessibilityLabel(editLabel).accessibilityValue(description)
    }
}

struct ParametersSpace: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.studioScale) private var scale
    @State private var adding = false
    @State private var name = ""
    @State private var expression = ""
    @FocusState private var focus:Bool
    @State private var split = 0.48
    var body:some View {
        let book = store.book
        let values = (try? book.values()) ?? [:]
        let usage = (try? book.usage(values)) ?? [:]
        let i = Ink(scheme)
        GeometryReader { area in
            let width = area.size.width, compact = width < 560 || scale > 1.1
            let labelWidth = min(width*0.26,190)
            let valueWidth = min(width*0.19,130)
            VStack(spacing:0) {
                Viewport().frame(maxWidth:.infinity,maxHeight:.infinity)
                FractionDivider(fraction:$split,height:area.size.height)
                VStack(spacing:0) {
                    HStack(spacing:8) {
                        Text("Parameters").fontUI(15,.semibold)
                        if !compact { Text("\(book.variables.count) values · \(book.links.count) links").fontUI(12).foregroundStyle(i.muted) }
                        Spacer(minLength:4)
                        if !book.variables.isEmpty {
                            Tool(adding ? "Cancel" : "Add parameter",adding ? "xmark" : "plus",words:true) {
                                adding.toggle()
                                focus = adding
                            }.disabled(!adding && book.variables.count >= 64)
                        }
                        Menu {
                            Button("Import parameter JSON…") { store.importBook() }
                            Button("Export parameter JSON…") { store.saveArtifact("Parameters","json") { try jsonBytes(store.book) } }
                        } label: { Image(systemName:"ellipsis.circle").fontUI(15) }
                            .lowKeyMenu().accessibilityLabel("Parameter data")
                    }.padding(.horizontal,14).frame(height:42)
                    if adding || book.variables.isEmpty {
                        HStack(spacing:8) {
                            TextField("Name",text:$name).frame(width:labelWidth).focused($focus).accessibilityLabel("New parameter name")
                            TextField("Value or formula",text:$expression).accessibilityLabel("New parameter formula").onSubmit { create() }
                            Tool("Add","plus",words:true,primary:true) { create() }.disabled(name.isEmpty || expression.isEmpty)
                        }.textFieldStyle(.roundedBorder).padding(.horizontal,14).padding(.bottom,9)
                    }
                    Rule()
                    if book.variables.isEmpty {
                        VStack(alignment:.leading,spacing:10) {
                            Hint("Enter a name such as span and a length in mm. Other formulas can use span / 2. Select a component and link a field in the inspector.")
                            Button("Open adjustable gantry") { store.newProject(.gantry) }
                        }.padding(18).frame(maxWidth:.infinity,alignment:.leading)
                        Spacer(minLength:0)
                    } else {
                        HStack(spacing:9) {
                            PanelTitle("Name").frame(width:labelWidth,alignment:.leading)
                            PanelTitle("Formula").frame(maxWidth:.infinity,alignment:.leading)
                            PanelTitle("Value").frame(width:valueWidth,alignment:.trailing)
                            PanelTitle("Uses").frame(width:53)
                            Color.clear.frame(width:30,height:1)
                        }.padding(.horizontal,14).frame(height:28).background(i.base)
                        ScrollView {
                            LazyVStack(spacing:0) {
                                ForEach(book.variables) { variable in
                                    VariableRow(variable:variable,value:values[variable.id] ?? 0,links:usage[variable.id] ?? [],
                                                labelWidth:labelWidth,valueWidth:valueWidth)
                                }
                            }
                        }
                    }
                }.frame(height:area.size.height*split).background(i.panel)
            }
        }
    }
    private func create() {
        let key = name.trimmingCharacters(in:.whitespacesAndNewlines)
        let value = expression.trimmingCharacters(in:.whitespacesAndNewlines)
        if store.updateBook("Add "+key,{ $0.variables.append(DesignVariable(name:key,expression:value)) }) {
            name = ""
            expression = ""
            adding = false
        }
    }
}

struct FractionDivider: View {
    @Binding var fraction:Double
    let height:Double
    @State private var start:Double?
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let i = Ink(scheme)
        Rule().overlay {
            Capsule().fill(start == nil ? i.quiet.opacity(0.6) : i.accent).frame(width:34,height:3)
                .frame(maxWidth:.infinity,minHeight:10).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:2,coordinateSpace:.global).onChanged {
                    if start == nil { start = fraction }
                    fraction = ((start ?? fraction)-$0.translation.height/max(1,height)).clamped(0.30,0.62)
                }.onEnded { _ in start = nil })
        }.zIndex(1)
            .accessibilityElement().accessibilityLabel("Table height").accessibilityValue("\(Int(fraction*100)) percent")
            .accessibilityAdjustableAction { direction in fraction = (fraction + (direction == .increment ? 0.05 : -0.05)).clamped(0.30,0.62) }
    }
}

private struct VariableRow:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let variable:DesignVariable
    let value:Double
    let links:[ParameterLink]
    let labelWidth,valueWidth:Double
    var body:some View {
        let i = Ink(scheme)
        HStack(spacing:9) {
            EditText("Rename "+variable.name,variable.name) { name in
                store.updateBook("Rename "+variable.name) { try $0.rename(variable.name,to:name) }
            }.frame(width:labelWidth).help("Rename throughout the project")
            EditText("Formula for "+variable.name,variable.expression) { store.setVariable(variable.name,$0) }
                .frame(maxWidth:.infinity).help(variable.expression)
            Text(number(value,places:6) == "0" && value != 0 ? magnitude(value) : number(value,places:6))
                .fontUI(12.5,.medium,mono:true).foregroundStyle(variable.literal == nil ? i.accent : i.label)
                .lineLimit(1).minimumScaleFactor(0.75).frame(width:valueWidth,alignment:.trailing)
                .help(entryLabel(value))
            Menu {
                ForEach(links) { link in
                    if let part = store.project.part(link.part) {
                        Button(part.name+" · "+link.field.title) { store.select(part.id); store.showInspector = true; store.fit(onlySelection:true) }
                    }
                }
            } label: {
                HStack(spacing:4) {
                    Image(systemName:"link").fontUI(11)
                    Text(String(links.count)).fontUI(12,mono:true)
                }.foregroundStyle(links.isEmpty ? i.muted : i.accent)
            }.lowKeyMenu().disabled(links.isEmpty).frame(width:53).accessibilityLabel("Uses of "+variable.name)
                .accessibilityValue("\(links.count) linked fields").help("Show all affected fields, including dependent formulas")
            Tool("Remove "+variable.name,"minus.circle") {
                store.updateBook("Remove "+variable.name) { $0.variables.removeAll { $0.name == variable.name } }
            }.foregroundStyle(i.muted)
        }.padding(.horizontal,14).padding(.vertical,4)
    }
}

struct ParametersInspector:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var name = ""
    var body:some View {
        let i = Ink(scheme), book = store.book
        VStack(alignment:.leading,spacing:0) {
            PanelGroup("Configurations") {
                ForEach(book.presets) { preset in
                    let active = book.matches(preset)
                    HStack(spacing:4) {
                        Button { store.applyPreset(preset.name) } label: {
                            HStack(spacing:8) {
                                Image(systemName:active ? "checkmark.circle.fill" : "circle").fontUI(14)
                                Text(preset.name).fontUI(13,active ? .semibold : .medium).lineLimit(1)
                                Spacer(minLength:0)
                            }.padding(.horizontal,8).frame(height:30)
                                .foregroundStyle(active ? i.accent : i.label)
                                .background(active ? i.selected : Color.clear,in:RoundedRectangle(cornerRadius:6)).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel("Apply "+preset.name).accessibilityAddTraits(active ? .isSelected : [])
                            .help(preset.inputs.keys.sorted().map { $0+" = "+entryLabel(preset.inputs[$0] ?? 0) }.joined(separator:"\n"))
                        Tool("Remove configuration "+preset.name,"minus.circle") {
                            store.updateBook("Remove configuration") { $0.presets.removeAll { $0.name == preset.name } }
                        }
                    }
                }
                HStack(spacing:5) {
                    TextField("Configuration name",text:$name).textFieldStyle(.roundedBorder).onSubmit { save() }
                    Tool("Save configuration","plus",primary:true) { save() }.disabled(name.isEmpty)
                }
                Hint("Save numeric inputs together. Formulas and links stay live.")
                if !book.presets.isEmpty {
                    Button("Compare configurations") {
                        store.workspace = .matrix
                        store.lab.run(store.project,store.scene)
                    }
                }
            }
            if let p = store.selected {
                LinkEditor(part:p).id(p.id)
            } else { Hint("Select a component to link its dimensions.").padding(14) }
            PanelGroup("Formula guide",open:book.variables.isEmpty) {
                Hint("Use numbers, parameter names, +, -, *, / and parentheses. A value assigned to a size or position is in mm. Blue values come from expressions.")
                Hint("Rename a parameter to update every reference. Use the link count to jump to affected parts. Removing a link keeps its last dimension.")
                Hint("Editing a driven size regenerates that component’s Python assignments. Save assignment files first to keep custom arithmetic.")
            }
        }
    }
    private func save() {
        let title = name.trimmingCharacters(in:.whitespacesAndNewlines)
        if store.updateBook("Save configuration",{ try $0.capture(title) }) { name = "" }
    }
}

private struct LinkEditor:View {
    @Environment(StudioStore.self) private var store
    let part:Part
    @State private var field:DrivenField?
    @State private var formula = ""
    var body:some View {
        let links = store.book.links.filter { $0.part == part.id }
        let available = DrivenField.allCases.filter { f in f.accepts(part) && !links.contains { $0.field == f } }
        let destination = field.flatMap { available.contains($0) ? $0 : nil } ?? available.first
        PanelGroup("Component links") {
            Text(part.name).fontUI(14,.semibold)
            ForEach(links) { link in
                KeyValue(link.field.title,millimetres(part[keyPath:link.field.path],places:4))
                HStack(spacing:5) {
                    EditText("Link for "+link.field.title,link.expression) { text in
                        store.updateBook("Change link") { b in
                            if let i = b.links.firstIndex(where:{ $0.id == link.id }) { b.links[i].expression = text }
                        }
                    }
                    Tool("Unlink "+link.field.title,"minus.circle",help:"Remove link and keep the current value") {
                        store.updateBook("Unlink "+link.field.title) { $0.links.removeAll { $0.id == link.id } }
                    }
                }.disabled(part.locked)
            }
            if let destination {
                Rule().padding(.vertical,3)
                ChoiceRow("Link field") {
                    Picker("Link field",selection:Binding(get:{ destination },set:{ field = $0 })) {
                        ForEach(available) { item in Text(item.title).tag(item) }
                    }
                }
                HStack(spacing:5) {
                    TextField("Formula in mm",text:$formula).textFieldStyle(.roundedBorder)
                    Tool("Link dimension","link",primary:true) {
                        let link = ParameterLink(part:part.id,field:destination,expression:formula)
                        if store.updateBook("Link "+destination.title,{ $0.links.append(link) }) { formula = ""; field = nil }
                    }.disabled(formula.isEmpty)
                }.disabled(part.locked)
            }
            if part.locked { Hint("Unlock the component to edit links.",warning:true) }
        }
    }
}

extension StudioStore {
    func importBook() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.message = "Choose a parameter book for this project. Links identify parts by UUID."
        guard panel.runModal() == .OK, let file = panel.url else { return }
        do {
            let b = try ParameterBook.decode(ProjectFile.readBytes(file))
            let candidate = try project.applying(b)
            let changed = zip(project.parts,candidate.parts).filter { $0.0 != $0.1 }.count
            let dialog = NSAlert()
            dialog.messageText = "Replace this project’s parameter book?"
            dialog.informativeText = "\(b.variables.count) values, \(b.links.count) links and \(b.presets.count) configurations. \(changed) components will change. Undo restores the previous book."
            dialog.addButton(withTitle:"Import")
            dialog.addButton(withTitle:"Cancel")
            guard dialog.runModal() == .alertFirstButtonReturn else { return }
            updateBook("Import parameters") { $0 = b }
        } catch { self.error = error.localizedDescription }
    }
}
