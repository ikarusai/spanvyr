import SwiftUI

struct ExploreInspector: View {
    @Environment(StudioStore.self) private var store
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            if let b = store.beam, let part = store.selected {
                if store.exploration == .challenge {
                    GameControls(beam:b)
                } else {
                    PanelGroup("Reference beam") {
                        KeyValue(part.name,b.input.material.name)
                        KeyValue(b.load.support.label,millimetres(b.span))
                        KeyValue("Point",loadLabel(b.load.force)+" N at "+loadLabel(b.load.fraction*100)+"%")
                        if b.load.distributed != 0 { KeyValue("Line",loadLabel(b.load.distributed)+" N/m") }
                        if b.load.couple != 0 { KeyValue("End",loadLabel(b.load.couple)+" N·m") }
                        Button("Edit loads in Simulation") { store.workspace = .simulation }
                    }
                    if store.exploration == .search {
                        SearchControls(spec:store.project.searchSpec)
                    } else {
                        GeometryEditor(part:part).disabled(part.locked)
                        MaterialEditor(part:part).disabled(part.locked)
                    }
                }
            } else {
                PanelGroup("Beam studies") {
                    Hint("The solver needs a straight beam with a constant cross section.")
                    Button("Add beam") { store.add(.beam) }
                }
            }
        }
    }
}

struct SearchControls: View {
    @Environment(StudioStore.self) private var store
    let spec: SearchSpec
    var body: some View {
        PanelGroup("Design limits") {
            ChoiceRow("Section") {
                let options:[(Profile?,String)] = [(nil,"All profiles")] + Profile.allCases.map { (Optional($0),$0.name) }
                StudioChoice(label:"Sections in search",selection:spec.profile,options:options) { value in
                    store.configureSearch { $0.profile = value }
                }
            }
            NumberRow("Peak |δ| ≤",spec.maxDisplacement*1000,by:0.1) { n in store.configureSearch { $0.maxDisplacement = n/1000 } }
            NumberRow("Peak |σ| ≤",spec.maxStress/1e6,"MPa") { n in store.configureSearch { $0.maxStress = n*1e6 } }
            NumberRow("Mass ≤",spec.maxMass*1000,"g",by:5) { n in store.configureSearch { $0.maxMass = n/1000 } }
            NumberRow("Point k ≥",spec.minStiffness/1000,"N/mm") { n in store.configureSearch { $0.minStiffness = n*1000 } }
            Hint("Also checks L/h ≥ 10, peak motion ≤ 5% of span, strain ≤ 0.2% and the material stress limit.")
            Button("Reset search") { store.configureSearch { $0 = SearchSpec() } }
        }
        PanelGroup("Sweep materials") {
            Hint("Leave all unchecked to use the selected beam’s material. Search limits are separate from Verify checks.")
            ForEach(Material.library) { material in
                Toggle(material.name,isOn:Binding(get:{ spec.materials?.contains(material) == true },set:{ on in
                    store.configureSearch { config in
                        var list = config.materials ?? []
                        if on { list.append(material) } else { list.removeAll { $0 == material } }
                        config.materials = list.isEmpty ? nil : list
                    }
                }))
            }
        }
        axis("Width",\.width,2)
        axis("Height",\.height,1)
        if spec.profile != .solid { axis("Wall",\.wall,0.5) }
        Hint("Up to 15,000 combinations. Ranges include the lower bound and every step through the upper bound.").padding(14)
    }
    private func axis(_ label: String, _ key: WritableKeyPath<SearchSpec,SweepAxis>,_ step:Double) -> some View {
        let axis = spec[keyPath:key]
        return PanelGroup(label + " range") {
            NumberRow("Min "+label.lowercased(),axis.min*1e3,by:step) { n in
                store.configureSearch { $0[keyPath:key].min = n/1000 }
            }
            NumberRow("Max "+label.lowercased(),axis.max*1e3,by:step) { n in
                store.configureSearch { $0[keyPath:key].max = n/1000 }
            }
            NumberRow(label+" step",axis.step*1e3,by:min(step,0.5)) { n in
                store.configureSearch { $0[keyPath:key].step = n/1000 }
            }
        }
    }
}

struct GameControls: View {
    @Environment(StudioStore.self) private var store
    let beam: BeamSolution
    var body: some View {
        @Bindable var store = store
        let game = store.challenge
        let eligible = game.eligible(beam.input)
        let size = beam.input.size
        PanelGroup("Challenge") {
            Picker("Challenge",selection:$store.challenge) {
                ForEach(Challenge.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("Challenge")
            KeyValue("Span",millimetres(game.input.size.length))
            KeyValue("Material",game.input.material.name)
            KeyValue("Tip force",loadLabel(game.input.load.force)+" N")
            Button(eligible ? "Restart from solid" : "Load starting beam") { store.applyVariant(game.input) }
                .buttonStyle(.borderedProminent).disabled(store.selected?.locked != false)
            Hint("Replaces the selected beam’s section, material and loads. Undo restores them.")
        }
        if store.selected?.locked == true {
            Hint("Unlock the component to change its section.",warning:true).padding(14)
        } else if eligible {
            PanelGroup("Your section") {
                ChoiceRow("Profile") {
                    StudioChoice(label:"Challenge profile",selection:size.profile,options:Profile.allCases.map { ($0,$0.name) }) { profile in
                        change { d in
                            d.profile = profile
                            if !game.spec.wall.includes(d.wall) { d.wall = game.input.size.wall }
                        }
                    }
                }
                length("Width",\.width,game.spec.width)
                length("Height",\.height,game.spec.height)
                if size.profile != .solid { length("Wall",\.wall,game.spec.wall) }
                Hint("Dimensions follow the fixed scoring grid.")
            }
        }
        PanelGroup("How to score") {
            Hint("Meet every limit, then reduce mass. The lightest feasible design earns 100 points. Each other qualifying score is 100 × lightest mass / your mass.")
            Hint("An elastic bending exercise only. A real thin wall can buckle before reaching the stress limit.")
        }
    }
    private func length(_ label:String,_ key:WritableKeyPath<Dimensions,Double>,_ axis:SweepAxis) -> some View {
        ChoiceRow(label) {
            let current = Int(((beam.input.size[keyPath:key]-axis.min)/axis.step).rounded())
            let options = ((try? axis.values()) ?? []).enumerated().map { ($0.offset,millimetres($0.element)) }
            StudioChoice(label:label+" in millimetres",selection:current,options:options) { index in
                change { $0[keyPath:key] = axis.min + Double(index)*axis.step }
            }
        }
    }
    private func change(_ edit:(inout Dimensions)->Void) {
        var input = beam.input
        edit(&input.size)
        guard store.challenge.eligible(input) else { store.error = "Choose a dimension on the challenge grid."; return }
        store.applyVariant(input)
    }
}
