import SwiftUI

struct OutputMenu:View {
    @Environment(StudioStore.self) private var store
    var body: some View {
        Menu {
            section([.drawing,.report])
            Divider()
            section(ExportKind.mesh)
            Divider()
            section(ExportKind.tables)
        } label: { Label("Export",systemImage:"square.and.arrow.up") }
            .lowKeyMenu().accessibilityLabel("Export files")
    }
    private func section(_ list:[ExportKind]) -> some View {
        ForEach(list) { kind in
            Button(kind.title+"…") { store.exportFile(kind) }.disabled(store.output.issue(kind) != nil)
        }
    }
}

struct DocumentTools: View {
    @Environment(StudioStore.self) private var store
    var compact:Bool
    var body: some View {
        @Bindable var store = store
        OutputMenu()
        Rule(vertical:true).frame(height:20).padding(.horizontal,5)
        if store.documentTab == .drawing {
            Picker("Drawing and geometry scope",selection:$store.outputScope) {
                ForEach(OutputScope.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().fixedSize().accessibilityLabel("Drawing and geometry scope")
        }
        if let kind = store.documentTab.export {
            Tool("Save "+kind.type.uppercased(),"arrow.down.doc",words:!compact) { store.exportFile(kind) }
                .disabled(store.output.issue(kind) != nil)
        }
    }
}

struct Documentation: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let i = Ink(scheme)
        VStack(spacing:0) {
            HStack(spacing:6) {
                ForEach(DocumentTab.allCases) { tab in
                    let active = store.documentTab == tab
                    Button { store.documentTab = tab } label: {
                        Text(tab.rawValue).fontUI(12.5,.medium).padding(.horizontal,9).frame(height:30).contentShape(Rectangle())
                    }.buttonStyle(QuietStyle(active:active)).accessibilityAddTraits(active ? .isSelected : [])
                }
                Spacer(minLength:0)
            }.padding(.horizontal,13).frame(height:46).background(i.panel)
            Rule()
            switch store.documentTab {
            case .drawing: PDFPreview(kind:.drawing)
            case .report: PDFPreview(kind:.report)
            case .bill: BillView(inventory:store.output.inventory)
            case .tools: ExtensionPanel(input:store.output.toolInput)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity).background(i.base)
    }
}

struct BillView: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let inventory:Inventory
    var body: some View {
        let i = Ink(scheme)
        GeometryReader { g in
            let full = g.size.width>650*store.textScale
            ScrollView {
                VStack(alignment:.leading,spacing:15) {
                    Text("Bill of materials").fontUI(21,.semibold)
                    HStack {
                        Metric("Sources",String(inventory.lines.count))
                        Metric("Instances",String(inventory.count))
                        Metric("Total mass",massLabel(inventory.mass),tint:i.accent)
                        if full { Metric("Volume",magnitude(inventory.volume*1e6),"cm³") }
                    }.padding(14).background(i.panel,in:RoundedRectangle(cornerRadius:11))
                    if let center = inventory.center { KeyValue("Centre of mass",positionLabel(center)) }
                    Hint("Select a line to locate its source. Hidden components and copies count. Boolean tools are omitted. Part overlaps count separately.")
                    if !inventory.lines.isEmpty {
                        row("Component","Material","Qty","Unit","Subtotal",full)
                            .fontUI(12,.semibold).foregroundStyle(i.muted)
                        Rule()
                        LazyVStack(spacing:3) {
                            ForEach(inventory.lines) { item in
                                billRow(item,full)
                            }
                        }
                    }
                }.padding(18)
            }
        }
    }
    private func billRow(_ item:BillLine,_ full:Bool) -> some View {
        let label = item.part.name+", "+item.part.material.name
        let units = "quantity "+String(item.count)+", mass "+massLabel(item.mass)
        let active = store.selection == item.id
        return Button { store.select(item.id) } label: {
            row(item.part.name,item.part.material.name,String(item.count),massLabel(item.unitMass),massLabel(item.mass),full)
                .fontUI(12.5,.medium).monospacedDigit().frame(minHeight:32).contentShape(Rectangle())
        }.buttonStyle(QuietStyle(active:active))
            .accessibilityLabel(label+", "+units)
            .accessibilityAddTraits(active ? .isSelected : [])
    }
    private func row(_ name:String,_ material:String,_ count:String,_ unit:String,_ subtotal:String,_ full:Bool) -> some View {
        HStack(spacing:7) {
            Text(name).frame(maxWidth:.infinity,alignment:.leading).lineLimit(2)
            Text(material).frame(maxWidth:.infinity,alignment:.leading).lineLimit(2)
            Text(count).frame(width:39,alignment:.trailing)
            if full { Text(unit).frame(width:99,alignment:.trailing) }
            Text(subtotal).frame(width:90,alignment:.trailing)
        }.padding(.horizontal,10)
    }
}

struct ExtensionPanel: View {
    @Environment(\.colorScheme) private var scheme
    let input:ToolInput
    var body: some View {
        let registry = ToolRegistry.standard
        let i = Ink(scheme)
        ScrollView {
            VStack(alignment:.leading,spacing:17) {
                Text("Engineering tools").fontUI(21,.semibold)
                Hint("These read-only tools run locally on the current project. Select a different component to update the results.")
                ForEach(registry.tools,id:\.key) { plugin in
                    let value = Result { try registry.result(plugin.key,input:input) }
                    VStack(alignment:.leading,spacing:12) {
                        Text(plugin.title).fontUI(16,.semibold).foregroundStyle(i.accent)
                        switch value {
                        case .failure(let e): Hint(e.localizedDescription,warning:true)
                        case .success(let info):
                            ForEach(Array(info.fields.enumerated()),id:\.offset) { _,field in
                                KeyValue(field.name,field.value)
                            }
                            Rule()
                            Hint(info.explanation)
                        }
                    }.padding(17).background(i.panel,in:RoundedRectangle(cornerRadius:12))
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(20)
        }
    }
}
