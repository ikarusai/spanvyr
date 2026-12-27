import SwiftUI

struct AssemblyTools: View {
    @Environment(StudioStore.self) private var store
    var compact: Bool
    var body: some View {
        Tool("Select","cursorarrow",active:store.pointer == .select) { store.pointer = .select }
        Tool("Move","arrow.up.and.down.and.arrow.left.and.right",active:store.pointer == .move,words:!compact) {
            store.pointer = .move
        }.disabled(store.explode>0)
        Tool("Measure","ruler",active:store.pointer == .measure,words:!compact) {
            store.pointer = .measure
            store.assemblyTab = .inspect
            store.showInspector = true
        }.disabled(store.explode>0)
        Tool("Snap","dot.scope",active:store.snap) { store.snap.toggle() }
        Rule(vertical:true).frame(height:20).padding(.horizontal,4)
        Tool("Section","circle.lefthalf.filled",active:store.display.cut != nil,words:!compact) {
            store.assemblyTab = .inspect
            store.showInspector = true
            store.toggleSection()
        }
        Tool("Explode","arrow.up.left.and.arrow.down.right",active:store.explode>0,words:!compact) {
            store.assemblyTab = .inspect
            store.showInspector = true
            store.setExplode(store.explode > 0 ? 0 : 0.55)
        }
        Tool("Duplicate","plus.square.on.square") { store.duplicate() }.disabled(store.selected == nil)
    }
}

struct AssemblyInspector: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        @Bindable var store = store
        VStack(alignment:.leading,spacing:0) {
            VStack(alignment:.leading,spacing:10) {
                Text(store.selected?.name ?? store.project.title).fontUI(15,.semibold)
                Picker("Assembly inspector",selection:$store.assemblyTab) {
                    ForEach(AssemblyTab.allCases) { tab in Text(tab.rawValue).tag(tab) }
                }.pickerStyle(.segmented).labelsHidden()
            }.padding(13)
            if store.assemblyTab == .inspect {
                ExaminationControls()
            } else if let part = store.selected {
                if part.locked { Hint("Unlock this component to edit its placement.",warning:true).padding(13) }
                VStack(alignment:.leading,spacing:0) {
                    switch store.assemblyTab {
                    case .joints:
                        JointComposer(part:part,others:store.project.parts.filter { $0.id != part.id })
                        AlignEditor(part:part)
                    case .pattern: PatternComposer(part:part)
                    case .inspect: EmptyView()
                    }
                    PlacementEditor(part:part)
                    PanelGroup("Component") {
                        EditText("Component name",part.name) { n in store.editPart("Rename") { $0.name = n } }
                        EditText("Group",part.group) { n in store.editPart("Group") { $0.group = n } }
                    }
                }.disabled(part.locked)
            } else { EmptyPanel(icon:"square.3.layers.3d",title:"Select a component",text:"Choose a part to link it or create a pattern.") }
        }
    }
}

struct JointComposer: View {
    @Environment(StudioStore.self) private var store
    let part: Part
    let others: [Part]
    @State private var link: Joint
    @State private var preserve = true

    init(part: Part, others: [Part]) {
        self.part = part
        self.others = others
        _link = State(initialValue:part.joint ?? Joint(parent:others.first?.id ?? part.id))
    }

    var body: some View {
        PanelGroup("Attachment") {
            if others.isEmpty {
                Hint("Add a second component to attach a joint.")
            } else {
                Picker("Parent",selection:$link.parent) {
                    ForEach(others) { p in Text(p.name).tag(p.id) }
                }.onChange(of:link.parent) { _,_ in link.parentAnchor = .center }
                Picker("Joint",selection:$link.kind) {
                    ForEach(JointKind.allCases) { kind in Text(kind.rawValue).tag(kind) }
                }.pickerStyle(.segmented).labelsHidden().onChange(of:link.kind) { _,_ in link.value = 0 }
                if let parent = store.project.part(link.parent) {
                    ChoiceRow("Parent datum") {
                        StudioChoice(label:"Parent datum",selection:link.parentAnchor,options:Anchor.choices(parent).map { ($0,$0.rawValue) }) { link.parentAnchor = $0 }
                    }
                }
                ChoiceRow("Part datum") {
                    StudioChoice(label:"Part datum",selection:link.childAnchor,options:Anchor.choices(part).map { ($0,$0.rawValue) }) { link.childAnchor = $0 }
                }
                if link.kind != .rigid {
                    Picker("Joint axis",selection:$link.axis) {
                        ForEach(Axis.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                }
                if part.joint == nil || connectionChanged {
                    Toggle("Keep world position",isOn:$preserve).fontUI(12)
                    Hint(preserve ? "Keeps the current pose as the initial joint offset." : "Matches the two datums with zero local offset.")
                }
                if link.kind == .hinge {
                    NumberRow("Rotation",link.value*180 / .pi,"°",by:5) { n in link.value = n * .pi / 180 }
                }
                if link.kind == .slider {
                    NumberRow("Travel",link.value*1000) { n in link.value = n/1000 }
                }
                HStack {
                    Button(part.joint == nil ? "Attach" : "Apply joint") {
                        if connectionChanged || part.joint == nil { store.setJoint(link,keepingWorld:preserve) }
                        else { store.editPart("Set joint travel",id:part.id) { $0.joint = link } }
                    }.buttonStyle(.borderedProminent).disabled(link == part.joint)
                    if part.joint != nil {
                        Button("Detach") { store.setJoint(nil,keepingWorld:true) }
                    }
                }
                Hint("Datums use nominal envelope midpoints. A joint positions the child without contact or collision analysis.")
            }
        }.onChange(of:part.joint) { _,updated in
            if let updated { link = updated } else if let p = others.first { link = Joint(parent:p.id) }
        }
    }

    private var connectionChanged: Bool {
        guard var existing = part.joint else { return true }
        existing.value = link.value
        return existing != link
    }
}

struct AlignEditor: View {
    @Environment(StudioStore.self) private var store
    let part: Part
    @State private var target: UUID?
    @State private var axis = Axis.x
    @State private var mode = AlignMode.centers
    var body: some View {
        PanelGroup("Align bounds",open:false) {
            Picker("Target",selection:$target) {
                Text("Choose…").tag(UUID?.none)
                ForEach(store.project.parts.filter { $0.id != part.id }) { p in Text(p.name).tag(Optional(p.id)) }
            }
            Picker("World axis",selection:$axis) {
                ForEach(Axis.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            Picker("Match",selection:$mode) {
                ForEach(AlignMode.allCases) { Text($0.rawValue).tag($0) }
            }
            Button("Align") { if let target { store.align(to:target,axis:axis,mode:mode) } }
                .disabled(store.project.part(target) == nil)
            Hint("Matches placed mesh bounds along one world axis. Works on the primary instance.")
        }
    }
}

struct PatternComposer: View {
    @Environment(StudioStore.self) private var store
    let part: Part
    @State private var values: Pattern
    init(part:Part) {
        self.part = part
        _values = State(initialValue:part.pattern ?? Pattern())
    }
    var body: some View {
        PanelGroup("Instance pattern") {
            Picker("Type",selection:$values.kind) {
                ForEach(Repetition.allCases) { t in Text(t.rawValue).tag(t) }
            }.pickerStyle(.segmented).labelsHidden()
            Picker("World axis",selection:$values.axis) {
                ForEach(Axis.allCases) { a in Text(a.rawValue).tag(a) }
            }.pickerStyle(.segmented)
            if values.kind != .mirror {
                StudioCounter(name:"Instances",value:values.count,range:2...32) { values.count = $0 }
            }
            switch values.kind {
            case .linear: NumberRow("Pitch",values.pitch*1000) { values.pitch = $0/1000 }
            case .circular:
                NumberRow("Step",values.step*180 / .pi,"°",by:5) { values.step = $0 * .pi/180 }
                Button("Space over 360°") { values.step = 2 * .pi / Double(values.count) }
                ForEach(Axis.allCases.filter { $0 != values.axis }) { axis in
                    NumberRow("Pivot " + axis.rawValue,values.pivot[axis.index]*1000) { values.pivot[axis.index] = $0/1000 }
                }
            case .mirror:
                NumberRow("Plane " + values.axis.rawValue,values.pivot[values.axis.index]*1000) { values.pivot[values.axis.index] = $0/1000 }
            }
            HStack {
                Button("Apply pattern") {
                    if store.editPart("Set pattern",id:part.id,{ $0.pattern = values }) { store.fit() }
                }.buttonStyle(.borderedProminent).disabled(values==part.pattern)
                if part.pattern != nil {
                    Button("Remove") {
                        store.editPart("Remove pattern",id:part.id) { $0.pattern = nil }
                        store.fit()
                    }
                }
            }
            Hint("Includes the original. A pattern repeats this component only. Instance material and geometry follow the source. Overlaps count in the mass total.")
            if let p = part.pattern {
                KeyValue("Copies",String(p.kind == .mirror ? 2 : p.count))
                if let b = store.body { KeyValue("Combined mass",massLabel(b.mass*Double(p.kind == .mirror ? 2 : p.count))) }
            }
        }.onChange(of:part.pattern) { _,new in values = new ?? Pattern() }
    }
}

struct ExaminationControls: View {
    @Environment(StudioStore.self) private var store
    @State private var target: UUID?
    var body: some View {
        PanelGroup("Exploded view") {
            StudioSlider(label:"Exploded spacing",value:store.explode,maximum:1.5,step:0.05) { store.setExplode($0) }
            NumberRow("Spread",store.explode*100,"%",by:5) { store.setExplode($0.clamped(0,150)/100) }
            Button("Reset view") { store.setExplode(0) }.disabled(store.explode == 0)
            Hint("Only the preview moves. Distances below use assembled coordinates.")
        }
        PanelGroup("Section plane") {
            Toggle("Cut through model",isOn:Binding(get:{ store.display.cut != nil },set:{ on in store.display.cut = on ? CutPlane() : nil }))
            if let cut = store.display.cut {
                Picker("Normal",selection:Binding(get:{ cut.axis },set:{ store.display.cut?.axis = $0 })) {
                    ForEach(Axis.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                StudioSlider(label:"Section position",value:cut.fraction,step:0.005) { store.display.cut?.fraction = $0 }
                let bounds = store.displayed.bounds
                let min = bounds.low[cut.axis.index], span = bounds.span[cut.axis.index]
                if !bounds.empty && span>0 {
                    NumberRow("World "+cut.axis.rawValue,(min+span*cut.fraction)*1000) { n in
                        store.display.cut?.fraction = ((n/1000-min)/span).clamped(0,1)
                    }
                }
                Toggle("Flip retained side",isOn:Binding(get:{ cut.reversed },set:{ store.display.cut?.reversed = $0 }))
                if let slice = store.slice { KeyValue("Cut area",magnitude(slice.area*1e6)+" mm²") }
                Hint("Orange contours include hidden edges of visible meshes. Areas sum per component in the current view.")
            }
        }
        if let b = store.body {
            PanelGroup("Measure") {
                KeyValue("Origin",positionLabel(b.frame.origin))
                KeyValue("Centroid",positionLabel(b.center))
                Picker("Other part",selection:$target) {
                    Text("Choose…").tag(UUID?.none)
                    ForEach(store.project.parts.filter { $0.id != b.part.id }) { p in Text(p.name).tag(Optional(p.id)) }
                }
                if let other = store.scene.body(target) {
                    ForEach(Axis.allCases) { axis in
                        KeyValue(axis.rawValue+" axis angle",number(axisAngle(b.frame,other.frame,axis:axis),places:3)+"°")
                    }
                    let clearance = Requirement(id:"gap",part:b.part.id,metric:.clearance,expected:0,other:other.part.id)
                    if let gap = try? clearance.measure(store.scene) {
                        KeyValue("Box clearance",number(gap,places:5)+" mm")
                    } else { Hint("Clearance requires two unrotated, unpatterned solid boxes.") }
                    KeyValue("Centroid gap",millimetres((other.center-b.center).norm,places:4))
                    KeyValue("Origin gap",millimetres((other.frame.origin-b.frame.origin).norm,places:4))
                    KeyValue("ΔX, Y, Z",positionLabel(other.frame.origin-b.frame.origin))
                }
                if let distance = store.distance { KeyValue("Surface picks",millimetres(distance,places:4)) }
            }
        }
    }
}

struct SectionOverlay: View {
    let slice: Slice
    let camera: Camera
    var body: some View {
        Canvas { ctx,size in
            let lens = camera.lens(size.vector)
            var path = Path()
            for (a,b) in slice.segments {
                path.move(to:lens.project(a).cg)
                path.addLine(to:lens.project(b).cg)
            }
            ctx.stroke(path,with:.color(Color(hex:0xFF952E)),style:StrokeStyle(lineWidth:2.2,lineCap:.round))
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}
