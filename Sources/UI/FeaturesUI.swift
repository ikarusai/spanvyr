import SwiftUI

struct FeatureNodes: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let part: Part
    var body: some View {
        let i = Ink(scheme)
        if part.kind == .sketch {
            Button { store.openSketch(part.id) } label: {
                Label("Sketch · " + (part.form ?? Form()).kind.label,systemImage:"pencil.and.outline")
                    .fontUI(11.5,.medium).foregroundStyle(i.muted).padding(.leading,39).frame(height:24)
            }.buttonStyle(.plain).disabled(part.locked)
        }
        ForEach(part.stack) { f in
            Button { store.openFeature(f) } label: {
                Label(f.kind.label + (f.suppressed ? " · off" : ""),systemImage:f.kind.icon).fontUI(11.5,.medium)
                    .foregroundStyle(i.muted).padding(.leading,39).frame(height:24)
            }.buttonStyle(.plain).disabled(part.locked)
        }
    }
}

struct FeatureStackView: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let part: Part
    var body: some View {
        let i = Ink(scheme)
        let cache = store.scene
        PanelGroup("Features", open:part.kind == .sketch || !part.stack.isEmpty || cache.tools.contains(part.id)) {
            if part.kind == .sketch {
                let form = part.form ?? Form()
                HStack {
                    Label(form.kind.label,systemImage:"square.stack.3d.up").fontUI(13,.medium)
                    Spacer()
                    Tool("Change operation","slider.horizontal.3") { store.openFeature(form:true) }
                }
                if form.kind == .extrude { Hint("Change the operation to revolve, sweep or loft this outline.") }
            }
            if cache.tools.contains(part.id) {
                let users = store.project.parts.filter { $0.toolIDs.contains(part.id) }.map(\.name).joined(separator:", ")
                Hint("Tool for \(users). Excluded from totals and exports while in use.")
            }
            ForEach(Array(part.stack.enumerated()),id:\.element.id) { j,f in
                HStack(spacing:2) {
                    Button { store.openFeature(f) } label: {
                        VStack(alignment:.leading,spacing:3) {
                            Text("\(j+1)  " + f.kind.label).fontUI(12.5,.semibold)
                            Text(f.suppressed ? "Suppressed" : store.project.part(f.operand)?.name ?? f.summary)
                                .foregroundStyle(i.muted).fontUI(11.5).lineLimit(1)
                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).help("Edit " + f.kind.label)
                    Menu {
                        Button("Edit") { store.openFeature(f) }
                        Button(f.suppressed ? "Enable" : "Suppress") {
                            store.editPart("Toggle feature",id:part.id) { p in
                                if let k = p.stack.firstIndex(where: { $0.id == f.id }) { p.stack[k].suppressed.toggle() }
                            }
                        }
                        Button("Move earlier") { reorder(j,-1) }.disabled(j==0)
                        Button("Move later") { reorder(j,1) }.disabled(j+1 >= part.stack.count)
                        Divider()
                        Button("Remove feature", role:.destructive) {
                            store.editPart("Remove feature",id:part.id) { $0.stack.removeAll { $0.id == f.id } }
                        }
                    } label: { Image(systemName:"ellipsis.circle").frame(width:28,height:28) }
                    .lowKeyMenu().accessibilityLabel("Options for " + f.kind.label)
                }
            }
            Button { store.openFeature() } label: {
                Label("Add solid feature",systemImage:"plus").fontUI(12.5,.medium)
                    .frame(maxWidth:.infinity,minHeight:30)
            }.buttonStyle(QuietStyle(active:true)).disabled(!SolidKernel.available)
            if !SolidKernel.available { Hint(SolidKernel.missing,warning:true) }
            if part.kind == .beam && !part.activeFeatures.isEmpty {
                Hint("The modified solid is outside the uniform beam model. Suppress its features for a beam study.",warning:true)
            }
        }
    }
    private func reorder(_ index: Int,_ delta:Int) {
        store.editPart("Reorder feature",id:part.id) { p in
            guard p.stack.indices.contains(index) && p.stack.indices.contains(index+delta) else { return }
            p.stack.swapAt(index,index+delta)
        }
    }
}

struct FeatureDialog: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let part: Part
    let profile: Bool
    @State private var op: Feature
    @State private var form: Form

    init(part: Part, existing: Feature?, profile: Bool) {
        self.part = part
        self.profile = profile
        self._op = State(initialValue:existing ?? Feature(kind:.hole))
        self._form = State(initialValue:part.form ?? Form())
    }
    private var others: [Part] { store.project.parts.filter { $0.id != part.id && $0.kind != .truss } }
    private var blocked: Bool {
        (profile ? form.kind != .extrude && !SolidKernel.available :
        (!SolidKernel.available || op.kind.boolean && op.operand == nil)) || part.locked
    }
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            Label(part.name,systemImage:part.kind.icon).fontUI(15,.semibold)
            if profile { formOptions } else { featureOptions }
            Rule()
            if !SolidKernel.available { Hint(SolidKernel.missing,warning:true) }
            else if !profile || form.kind != .extrude {
                Hint("Studio rebuilds this part with local Open CASCADE. The previous solid is kept if the operation fails.")
            }
            HStack {
                Spacer()
                Button("Cancel") { store.sheet = nil }
                Button("Apply") {
                    if profile { store.editForm(form,id:part.id) }
                    else { store.applyFeature(op,to:part.id) }
                    if store.error == nil { store.sheet = nil }
                }.buttonStyle(.borderedProminent).disabled(blocked)
            }
        }.padding(19)
    }
    private var formOptions: some View {
        Group {
            Picker("Profile operation",selection:$form.kind) {
                ForEach(FormKind.allCases) { item in Text(item.label).tag(item) }
            }.pickerStyle(.segmented).labelsHidden()
            if form.kind == .sweep || form.kind == .revolve {
                NumberRow(form.kind == .sweep ? "Bend radius" : "Offset along X",form.radius*1000) { form.radius = $0 / 1000 }
                NumberRow("Angle",form.angle * 180 / .pi,"°",by:5) { form.angle = $0 * .pi / 180 }
                Hint(form.kind == .sweep ? "Sweep along a circular arc in YZ starting in +Z. Maximum 180°. The radius must exceed the profile’s highest Y." :
                        "Offset the sketch along X, then rotate it about the Y axis. The profile must stay entirely on the positive side of X.")
            } else if form.kind == .loft {
                NumberRow("End scale",form.scale,"×",by:0.1) { form.scale = $0 }
                Hint("A ruled loft joins the outline to a scaled copy centred on its centroid. Change the depth in the inspector.")
            } else { Hint("Extrude this planar outline symmetrically along Z using its current depth.") }
        }
    }
    private var featureOptions: some View {
        Group {
            Picker("Operation",selection:$op.kind) {
                ForEach(FeatureKind.allCases) { item in Label(item.label,systemImage:item.icon).tag(item) }
            }
            .onChange(of:op.kind) { _,value in
                op.operand = value.boolean ? op.operand ?? others.first?.id : nil
            }
            if op.kind.boolean {
                if others.isEmpty { Hint("Create another component for use as the Boolean tool.",warning:true) }
                else {
                    Picker("Tool",selection:$op.operand) {
                        Text("Choose a component").tag(UUID?.none)
                        ForEach(others) { p in Text(p.name + " · " + p.group).tag(Optional(p.id)) }
                    }
                    Hint("Uses the tool’s placed solid. Its source remains editable and is hidden on apply. Active tools are omitted from mass, parts lists and geometry exports. The result must be one connected solid.")
                }
            } else {
                NumberRow(amountLabel,op.amount*1000,by:0.25) { op.amount = $0 / 1000 }
                if op.kind == .fillet || op.kind == .chamfer {
                    Toggle("All edges",isOn:$op.allEdges)
                    if !op.allEdges { axisPicker("Straight edges parallel to") }
                }
                if op.kind == .shell {
                    axisPicker("Remove face toward +")
                    Hint("Offset inward, opening the outermost planar face aligned to the chosen positive axis.")
                }
                if op.kind == .hole {
                    axisPicker("Through axis")
                    let coords = Axis.allCases.filter { $0 != op.axis }
                    NumberRow("Centre " + coords[0].rawValue,op.offset.x*1000) { op.offset.x = $0 / 1000 }
                    NumberRow("Centre " + coords[1].rawValue,op.offset.y*1000) { op.offset.y = $0 / 1000 }
                    Hint("The hole runs through the complete part along its local axis. Centre coordinates are local to the part.")
                }
            }
        }
    }
    private var amountLabel: String {
        switch op.kind {
        case .hole,.fillet: "Radius"
        case .chamfer: "Equal setback"
        case .shell: "Wall thickness"
        default: "Dimension"
        }
    }
    private func axisPicker(_ label: String) -> some View {
        Picker(label,selection:$op.axis) {
            ForEach(Axis.allCases) { a in Text(a.rawValue).tag(a) }
        }.pickerStyle(.segmented)
    }
}
