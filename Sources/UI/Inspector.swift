import SwiftUI

struct Inspector: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let i = Ink(scheme)
        VStack(spacing: 0) {
            HStack {
                PanelTitle("Inspector")
                Spacer()
                if let part = store.selected {
                    Tool(part.locked ? "Unlock component" : "Lock component",part.locked ? "lock.fill" : "lock.open",
                         active: part.locked) { store.toggleLock(part.id) }
                }
                Tool("Hide inspector", "sidebar.right") { store.showInspector = false }
            }.padding(.horizontal, 12).frame(height: 42)
            Rule()
            ScrollView {
                if store.workspace == .documentation {
                    DocumentInspector().padding(.bottom,18)
                } else if store.workspace == .parameters {
                    ParametersInspector().padding(.bottom,18)
                } else if store.workspace == .cases {
                    CasesInspector().id(store.selection).padding(.bottom,18)
                } else if store.workspace == .matrix {
                    DesignStudyInspector().padding(.bottom,18)
                } else if store.workspace == .contacts {
                    ContactsInspector().padding(.bottom,18)
                } else if store.workspace == .experiment {
                    NotebookInspector().id(store.selection).padding(.bottom,18)
                } else if store.workspace == .optimize {
                    ExploreInspector().id(store.selection).padding(.bottom,18)
                } else if store.workspace == .assembly {
                    AssemblyInspector().id(store.selection).padding(.bottom,18)
                } else if store.studying {
                    StudyInspector().id(store.selection).padding(.bottom,18)
                } else if let part = store.selected {
                    PartInspector(part: part).id(part.id).padding(.bottom, 18)
                } else {
                    EmptyPanel(icon: "cursorarrow.click", title: "Select a component",
                               text: "Choose a part in the scene or click its surface to inspect dimensions and materials.")
                }
            }
        }
        .background(i.panel)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Properties inspector")
    }
}

struct PartInspector: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let part: Part
    var body: some View {
        let i = Ink(scheme)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: part.kind.icon).fontUI(19,.medium)
                    .foregroundStyle(i.accent).frame(width: 38, height: 38)
                    .background(i.selected, in: RoundedRectangle(cornerRadius: 9)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(part.name).fontUI(16,.semibold).lineLimit(2)
                    Text(part.kind.title + "   /   " + part.group).fontUI(12).foregroundStyle(i.muted).lineLimit(2)
                }
            }.padding(14).accessibilityElement(children: .combine)
            if part.locked { Hint("Unlock this component to make changes.", warning: true).padding(.horizontal,14).padding(.bottom,10) }
            VStack(alignment: .leading, spacing: 0) {
                GeometryEditor(part: part)
                if part.kind != .truss { FeatureStackView(part:part).id(!part.stack.isEmpty) }
                PlacementEditor(part: part)
                MaterialEditor(part: part)
                PanelGroup("Appearance") {
                    HStack(spacing: 5) {
                        ForEach(Finish.allCases) { finish in
                            Button { store.editPart("Change finish", id: part.id) { $0.finish = finish } } label: {
                                ZStack {
                                    Circle().fill(Color(rgb: finish.rgb)).frame(width: 19,height: 19)
                                    if finish == part.finish {
                                        Circle().stroke(i.label,lineWidth: 1.5).frame(width: 24,height: 24)
                                    }
                                }.frame(minWidth: 24, maxWidth: .infinity, minHeight: 27).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).help(finish.rawValue.capitalized)
                            .accessibilityLabel(finish.rawValue.capitalized + " finish")
                            .accessibilityAddTraits(finish == part.finish ? .isSelected : [])
                        }
                    }
                }
                PanelGroup("Identity", open: false) {
                    Hint("Component name")
                    EditText("Component name", part.name) { n in store.editPart("Rename component", id: part.id) { $0.name = n } }
                    Hint("Group")
                    EditText("Group", part.group) { g in store.editPart("Regroup", id: part.id) { $0.group = g } }
                }
            }.disabled(part.locked)
            ConstructionControls(part:part)
        }
    }
}

struct GeometryEditor: View {
    @Environment(StudioStore.self) private var store
    let part: Part
    var body: some View {
        PanelGroup("Geometry") {
            if part.kind == .beam {
                ChoiceRow("Section") {
                    StudioChoice(label:"Beam section",selection:part.size.profile,options:Profile.allCases.map { ($0,$0.name) }) { profile in
                        store.editPart("Change section",id:part.id) { $0.size.profile = profile }
                    }
                }
            }
            if part.kind == .truss {
                dimension("Rod radius", \.radius, step:0.25)
                if let truss = part.truss { KeyValue("Topology","\(truss.nodes.count) nodes · \(truss.bars.count) bars") }
                Hint("Use Simulation to edit the joint graph. Members are summed at centreline lengths.")
            } else if part.kind == .sketch {
                Tool("Edit sketch", "pencil.and.outline", words:true,primary:true) { store.openSketch(part.id) }
                if (part.form ?? Form()).kind.usesDepth { dimension("Depth Z", \.width) }
                if let outline = try? part.sketch?.outline(), let metrics = try? ProfileMetrics(outline) {
                    KeyValue("Area",magnitude(metrics.area*1e6) + " mm²")
                    KeyValue("Iₓ",magnitude(metrics.ix*1e12) + " mm⁴")
                    KeyValue("Iᵧ",magnitude(metrics.iy*1e12) + " mm⁴")
                }
            } else if part.kind.rectangular {
                dimension("Length", \.length)
                dimension("Width", \.width)
            } else { dimension("Radius", \.radius) }
            if part.kind != .sphere && part.kind != .sketch && part.kind != .truss { dimension(part.kind == .plate ? "Thickness" : "Height", \.height) }
            if part.kind == .tube || part.kind == .beam && part.size.profile != .solid { dimension("Wall", \.wall, step: 0.25) }
            if part.kind == .cone {
                let angle = atan2(part.size.radius, part.size.height)
                NumberRow("Half-angle", angle*180 / .pi, "°") { degrees in
                    store.editPart("Set cone angle", id: part.id) { p in
                        try require(degrees > 0 && degrees < 90, "The cone half-angle must be between 0° and 90°.")
                        p.size.radius = tan(degrees * .pi / 180) * p.size.height
                    }
                }
            }
        }
    }
    @ViewBuilder func dimension(_ label: String, _ key: WritableKeyPath<Dimensions,Double>, step: Double = 1) -> some View {
        if let link = store.project.parameters?.links.first(where:{ $0.part == part.id && $0.field.path == (\Part.size).appending(path:key) }) {
            LinkedDimension(label:label,link:link,mm:part.size[keyPath:key]*1000)
        } else {
            NumberRow(label, part.size[keyPath: key]*1e3, by: step) { n in
                store.editPart("Set " + label.lowercased(), id: part.id) { $0.size[keyPath: key] = n * 1e-3 }
            }
        }
    }
}

struct PlacementEditor: View {
    @Environment(StudioStore.self) private var store
    let part: Part
    @State private var rotate = false
    var body: some View {
        let global = store.worldPlacement && part.joint != nil
        let pose = global ? (store.scene.frames[part.id]?.pose ?? part.pose) : part.pose
        PanelGroup("Placement") {
            if let joint = part.joint {
                Toggle("World coordinates", isOn:Binding(get:{ store.worldPlacement },set:{ store.worldPlacement = $0 }))
                    .fontUI(12)
                if !global { Hint("Local offset from " + (store.project.part(joint.parent)?.name ?? "parent") + " attachment") }
            }
            Picker("Transform", selection: $rotate) {
                Text("Position").tag(false)
                Text("Rotation").tag(true)
            }.pickerStyle(.segmented).labelsHidden()
            ForEach(Axis.allCases) { axis in
                let j = axis.index
                if rotate {
                    NumberRow("Rotate \(axis.rawValue)", pose.angles[j]*180 / .pi, "°", by: 5) { value in
                        if global {
                            var new = pose
                            new.angles[j] = value * .pi / 180
                            store.setWorld(new.frame,id:part.id)
                        } else { store.editPart("Rotate " + axis.rawValue, id: part.id) { $0.pose.angles[j] = value * .pi / 180 } }
                    }
                } else if !global, let link = store.project.parameters?.link(part.id,[DrivenField.x,.y,.z][j]) {
                    LinkedDimension(label:axis.rawValue,link:link,mm:pose.origin[j]*1000)
                } else {
                    NumberRow(axis.rawValue, pose.origin[j] * 1e3) { value in
                        if global {
                            var new = pose
                            new.origin[j] = value/1000
                            store.setWorld(new.frame,id:part.id)
                        } else { store.editPart("Move " + axis.rawValue, id: part.id) { $0.pose.origin[j] = value / 1000 } }
                    }
                }
            }
        }
    }
}

struct MaterialEditor: View {
    @Environment(StudioStore.self) private var store
    let part: Part
    var body: some View {
        PanelGroup("Material") {
            ChoiceRow("Preset") {
                let presets = (Material.library.contains(part.material) ? [] : [part.material]) + Material.library
                StudioChoice(label:"Material library",selection:part.material,options:presets.map { ($0,$0.name) }) { material in
                    store.editPart("Set material",id:part.id) { $0.material = material }
                }
            }
            property("Density", \.density, "kg/m³", factor: 1, step: 10)
            property("Young’s E", \.modulus, "GPa", factor: 1e9, step: 0.1)
            property("Poisson ν", \.poisson, "", factor: 1, step: 0.01)
            property("Stress limit", \.limit, "MPa", factor: 1e6, step: 1)
            Hint("Nominal, isotropic inputs. The stress limit is an editable screening value.")
        }
    }
    func property(_ title: String, _ key: WritableKeyPath<Material,Double>, _ unit: String, factor: Double, step: Double) -> some View {
        NumberRow(title, part.material[keyPath: key] / factor, unit, by: step) { value in
            store.editPart("Change \(title)", id: part.id) { p in
                p.material[keyPath: key] = value * factor
                if !Material.library.contains(p.material) && !p.material.name.hasPrefix("Custom") {
                    p.material.name = "Custom \(p.material.name.prefix(16))"
                }
            }
        }
    }
}
