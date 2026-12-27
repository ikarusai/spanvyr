import SwiftUI

struct StudyTools: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduced: Bool { systemReduceMotion || store.reduceMotion }
    var compact: Bool

    var body: some View {
        @Bindable var store = store
        Menu {
            Picker("Colour field",selection:$store.field) {
                ForEach(store.study.fields) { field in Text(field.rawValue + " · " + field.unit).tag(field) }
            }.pickerStyle(.inline)
        } label: { Label(store.field.rawValue,systemImage:"paintpalette") }
            .lowKeyMenu().accessibilityLabel("Field").accessibilityValue(store.field.rawValue)
        Tool("Loads","arrow.down.to.line",active:store.showLoads,words:!compact) { store.showLoads.toggle() }
        Tool(store.playing ? "Stop" : "Animate",store.playing ? "pause.fill" : "play.fill",active:store.playing,words:!compact,
             help:reduced ? "Reduce Motion is on. Use the motion slider instead." : "Animate geometry only") {
            store.playing.toggle()
            if !store.playing { store.animateFrame(1) }
        }.disabled(store.study.maxMotion == 0 || reduced)
        Tool("True scale","1.square",active:store.actualScale,words:!compact,help:"Show motion at true scale") {
            store.actualScale.toggle()
            store.fitStudy()
        }.disabled(store.study.gain < 1 || store.study.maxMotion == 0)
        if case .beam = store.study {
            Tool("Beam FE","square.grid.3x3",words:!compact,help:"Compare 1D elements with the analytical solution") { store.sheet = .elements }
        }
    }
}

struct StudyInspector: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            if let p = store.selected, p.canStudyBeam || p.kind == .truss {
                HStack {
                    VStack(alignment:.leading,spacing:4) {
                        Text(p.name).fontUI(16,.semibold)
                        Text(p.kind == .beam ? "Euler–Bernoulli · static" : "Planar truss · static").fontUI(12).foregroundStyle(Ink(scheme).muted)
                    }
                    Spacer()
                }.padding(14)
                if p.locked { Hint("Unlock the component to edit this load case.",warning:true).padding(.horizontal,14).padding(.bottom,10) }
                if let problem = store.study.problem { Hint(problem,warning:true).padding(12) }
                if p.kind == .beam {
                    BeamControls(part:p).disabled(p.locked)
                } else if let t = p.truss {
                    TrussControls(part:p,truss:t).disabled(p.locked)
                }
                if store.study.problem == nil {
                    StudySummary()
                    MotionControls()
                }
                GeometryEditor(part:p).disabled(p.locked)
                MaterialEditor(part:p).disabled(p.locked)
            } else {
                EmptyPanel(icon:"waveform.path.ecg",title:"Choose a model",text:store.study.problem ?? "Choose a beam or a truss.")
                VStack(alignment:.leading,spacing:8) {
                    ForEach(store.project.parts.filter { $0.canStudyBeam || $0.kind == .truss }) { p in
                        Button(p.name) { store.select(p.id) }
                    }
                    Tool("Add beam","plus",words:true,primary:true) { store.add(.beam) }
                    Tool("Add truss","plus",words:true) { store.add(.truss) }
                }.padding(.horizontal,14)
            }
        }
    }
}

struct BeamControls: View {
    @Environment(StudioStore.self) private var store
    let part: Part
    private var load: BeamCase { part.load ?? BeamCase() }
    var body: some View {
        PanelGroup("Supports & loads") {
            Picker("End supports",selection:Binding(get:{ load.support },set:{ support in
                store.setLoad("Change supports",id:part.id) { data in
                    if data.support == .cantilever && support == .simple && data.fraction == 1 { data.fraction = 0.5 }
                    data.support = support
                }
            })) {
                ForEach(Supports.allCases) { type in Text(type.label).tag(type) }
            }.pickerStyle(.segmented).labelsHidden()
            if load.support == .simple {
                Hint("Pin at zero, roller at the far end. A tip load moves to midspan when switching to this support pair.")
            }
            NumberRow("Point force",load.force,"N",by:1) { n in store.setLoad("Point force",id:part.id) { $0.force = n } }
            NumberRow("Position",load.fraction*100,"%",by:5) { n in store.setLoad("Force location",id:part.id) { $0.fraction = n/100 } }
            StudioSlider(label:"Force location",value:load.fraction,detail:millimetres(load.fraction*part.size.length),end:{ store.finish() }) { n in
                store.setLoad("Force location",id:part.id,key:"location") { $0.fraction = n }
            }
            NumberRow("Uniform load",load.distributed,"N/m",by:5) { n in store.setLoad("Uniform load",id:part.id) { $0.distributed = n } }
            NumberRow("End moment",load.couple,"N·m",by:0.05) { n in store.setLoad("End moment",id:part.id) { $0.couple = n } }
            HStack {
                Button("Zero loads") {
                    store.setLoad("Zero loads",id:part.id) { $0.force = 0; $0.distributed = 0; $0.couple = 0 }
                }
                Button("10 N tip") { store.setLoad("Reset cantilever",id:part.id) { $0 = BeamCase() } }
            }
            Hint("Downward force and clockwise moment are positive. Self-weight and fixture mass are excluded.")
        }
    }
}

struct StudySummary: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        PanelGroup("Static results") {
            switch store.study {
            case .beam(let b):
                KeyValue("Max |δ|",magnitude(b.peakDisplacement*1000,places:4) + " mm")
                KeyValue("Peak |σ|",magnitude(b.peakStress/1e6,places:4) + " MPa")
                KeyValue("Peak |ε|",magnitude(b.peakStrain*1e6) + " µε")
                KeyValue("Left reaction",magnitude(b.leftReaction) + " N")
                if b.load.support == .cantilever { KeyValue("Root reaction",magnitude(b.rootMoment) + " N·m") }
                else { KeyValue("Right reaction",magnitude(b.rightReaction) + " N") }
                KeyValue("Beam mass",massLabel(b.mass))
                ForEach(b.warnings,id:\.self) { text in Hint(text,warning:true) }
                Button("Compare beam elements…") { store.sheet = .elements }
            case .truss(let t):
                let j = store.jointIndex.clamped(0,t.truss.nodes.count-1)
                KeyValue("Max |u|",magnitude(t.peakDisplacement*1000,places:4)+" mm")
                KeyValue("Peak |σ|",magnitude(t.peakStress/1e6,places:4)+" MPa")
                KeyValue("Bar mass",massLabel(t.mass))
                KeyValue("Joint \(j+1) X",magnitude(t.displacements[j].x*1000,places:4)+" mm")
                KeyValue("Joint \(j+1) Y",magnitude(t.displacements[j].y*1000,places:4)+" mm")
                if t.truss.nodes[j].support != .free {
                    KeyValue("Reaction X",magnitude(t.reactions[j].x)+" N")
                    KeyValue("Reaction Y",magnitude(t.reactions[j].y)+" N")
                }
                ForEach(t.warnings,id:\.self) { line in Hint(line,warning:true) }
            case .none: EmptyView()
            }
            Hint("Local axes. Linear elastic calculations for the selected component only.")
        }
    }
}

struct MotionControls: View {
    @Environment(StudioStore.self) private var store
    var body: some View {
        PanelGroup("Display motion") {
            KeyValue("Shape scale", magnitude(store.gain) + "×")
            StudioSlider(label:"Fraction of displayed motion",value:store.phase) { n in
                store.playing = false
                store.animateFrame(n)
            }
            Button("Full motion") { store.playing = false; store.animateFrame(1) }
            Hint("Only the drawn geometry moves. The field and diagrams show the full static load throughout.")
        }
    }
}

struct ElementStudy: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var rows = [ConvergenceRow]()
    @State private var error = ""
    @State private var example = false
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            if case .beam(let b) = store.study {
                Picker("Load case",selection:$example) {
                    Text("Current study").tag(false)
                    Text("Demo · 180 N/m").tag(true)
                }.pickerStyle(.segmented)
                if example { Hint("Simulated uniform load on the same beam and supports. Project loads are unchanged.") }
                Hint("Two-node Euler–Bernoulli elements solve the same support and loading problem as the analytical beam. Refining the mesh should reduce the sampled difference or leave it near rounding error.")
                Grid(alignment:.trailing,horizontalSpacing:23,verticalSpacing:10) {
                    GridRow {
                        Text("Elements")
                        Text("Max |Δδ| · mm")
                        Text("Max |Δσ| · MPa")
                    }.fontUI(12,.semibold)
                    ForEach(rows) { r in
                        GridRow {
                            Text("\(r.count)")
                            Text(String(format:"%.5g",r.displacementError*1e3))
                            Text(String(format:"%.5g",r.stressError*1e-6))
                        }.fontUI(13,.medium,mono:true)
                    }
                }
                .padding(14).frame(maxWidth:.infinity).background(Ink(scheme).field,in:RoundedRectangle(cornerRadius:9))
                if !error.isEmpty { Hint(error,warning:true) }
                else if rows.isEmpty { ProgressView() }
                Hint("Differences are sampled at eighth-element spacing, including element boundaries, the force location and analytical peak. Stress comes from displacement curvature. A tip force alone gives a cubic shape the elements can reproduce exactly.")
                Hint("1D bending only. No 3D continuum mesh, shear flexibility, contact, plasticity or large displacement.",warning:true)
                Button("Done") { store.sheet = nil }.keyboardShortcut(.defaultAction)
                    .task(id:example) {
                        rows = []
                        error = ""
                        let demo = example
                        do {
                            let computed = try await Task.detached {
                                var input = b.input
                                if demo { input.load = BeamCase(support:b.load.support,force:0,distributed:180) }
                                return try ConvergenceRow.study(BeamSolution(input))
                            }.value
                            if !Task.isCancelled { rows = computed }
                        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
                    }
            }
        }.padding(20)
    }
}
