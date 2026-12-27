import SwiftUI

struct SensitivityView: View {
    @Environment(\.colorScheme) private var scheme
    let beam: BeamSolution
    var body: some View {
        let i = Ink(scheme)
        let rows = Sensitivity.table(beam)
        let limit = max(1,rows.flatMap { [abs($0.displacement),abs($0.mass),abs($0.stress)] }.max() ?? 1)
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                Text("What changes most?").fontUI(22,.semibold)
                Hint("Estimated local % change in each result for a 1% increase in one input. Other inputs stay fixed, including the point force’s fraction of span.")
                if rows.isEmpty {
                    Hint("Apply a load that bends the beam to measure sensitivity.",warning:true)
                } else {
                    Grid(alignment:.leading,horizontalSpacing:14,verticalSpacing:12) {
                        GridRow {
                            Text("Input").foregroundStyle(i.muted)
                            Text("Peak |δ|").foregroundStyle(i.accent)
                            Text("Mass").foregroundStyle(i.green)
                            Text("Peak |σ|").foregroundStyle(i.orange)
                        }.fontUI(13,.semibold)
                        ForEach(rows) { row in
                            Rule().gridCellUnsizedAxes(.horizontal)
                            GridRow {
                                Text(row.parameter).fontUI(13,.medium)
                                cell("Deflection",row.displacement,i.accent,limit)
                                cell("Mass",row.mass,i.green,limit)
                                cell("Stress",row.stress,i.orange,limit)
                            }.accessibilityElement(children:.combine)
                        }
                    }.padding(16).background(i.panel,in:RoundedRectangle(cornerRadius:12))
                    HStack {
                        Image(systemName:"arrow.left").foregroundStyle(i.muted)
                        Hint("Decrease")
                        Spacer()
                        Hint("Increase")
                        Image(systemName:"arrow.right").foregroundStyle(i.muted)
                    }
                    Text("Why depth matters").fontUI(16,.semibold)
                    Text("I = b h³ / 12      δ ∝ 1 / (E I)      m = ρ A L").fontUI(14,.medium,mono:true).foregroundStyle(i.accent)
                    Hint("For a solid rectangle, doubling depth at fixed width doubles mass but makes the beam eight times as stiff. Hollow sections redistribute the same material farther from the neutral axis.")
                    Hint("Computed from the log ratio of the two responses at ±1%. Invalid perturbations are omitted. The line load acts over the full span.")
                }
                ForEach(beam.warnings,id:\.self) { Hint($0,warning:true) }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(20)
        }
    }
    private func cell(_ title:String,_ value:Double,_ tint:Color,_ maxValue:Double) -> some View {
        let ink = Ink(scheme)
        let label = (value >= 0.005 ? "+" : "") + number(abs(value)<0.005 ? 0 : value,places:2) + "%"
        return VStack(alignment:.leading,spacing:6) {
            Text(label).fontUI(13,.medium,mono:true)
            GeometryReader { g in
                let width = abs(value/maxValue)*g.size.width/2
                let start = g.size.width/2 - (value < 0 ? width : 0)
                Capsule().fill(ink.field).frame(height:7)
                Capsule().fill(tint).frame(width:width,height:7).offset(x:start)
                Rectangle().fill(ink.muted).frame(width:1,height:11).offset(x:g.size.width/2,y:-2)
            }.frame(height:9)
        }.accessibilityElement(children:.ignore).accessibilityLabel(title).accessibilityValue(label)
    }
}

struct ComparisonView: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let beam: BeamSolution
    var body: some View {
        let entries = store.project.variants
        let columns = [GridItem(.adaptive(minimum:200*store.textScale,maximum:362),spacing:12,alignment:.topLeading)]
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                HStack {
                    Text("Compare designs").fontUI(21,.semibold)
                    Spacer()
                    Text("\(entries.count) / 24 saved").fontUI(12,.medium).foregroundStyle(Ink(scheme).muted)
                }
                if entries.isEmpty { Hint("Save this beam as a reference, then adjust its section or material in the inspector.") }
                else { Hint("Saved variants freeze the section, material and loading. Apply replaces all three on the selected beam.") }
                LazyVGrid(columns:columns,alignment:.leading,spacing:12) {
                    card(beam,nil)
                    ForEach(entries) { variant in
                        if let b = try? BeamSolution(variant.input) { card(b,variant) }
                    }
                }
                Hint("Stiffness uses the force station. Strength / weight divides the point force at the assumed bending stress limit by the beam’s weight at 9.80665 m/s². Mixed loads have no single force limit. Buckling, shear and joints are excluded.")
            }.padding(18)
        }
    }

    private func card(_ b:BeamSolution, _ variant:Variant?) -> some View {
        let i = Ink(scheme)
        let same = b.load == beam.load && b.span == beam.span
        return VStack(alignment:.leading,spacing:9) {
            HStack {
                if let variant {
                    EditText("Variant name",variant.name) { name in
                        store.transact("Rename variant") { state in
                            if let j = state.project.variants.firstIndex(where:{ $0.id == variant.id }) { state.project.variants[j].name = name }
                        }
                    }
                    Tool("Remove "+variant.name,"trash") {
                        store.transact("Remove variant") { $0.project.variants.removeAll { $0.id == variant.id } }
                    }
                } else {
                    Image(systemName:"circle.inset.filled")
                    Text("Active beam").fontUI(14,.semibold)
                }
            }.foregroundStyle(variant == nil ? i.accent : i.label).frame(height:32)
            SectionGlyph(size:b.input.size).frame(height:80).frame(maxWidth:.infinity)
            Text(b.input.size.sectionTitle).fontUI(12,.semibold)
            KeyValue("Span",millimetres(b.span))
            KeyValue("Material",b.input.material.name)
            KeyValue("E",magnitude(b.input.material.modulus/1e9)+" GPa")
            Rule()
            KeyValue("Mass",massLabel(b.mass))
            KeyValue("Peak |δ|",magnitude(b.peakDisplacement*1000,places:3)+" mm")
            KeyValue("Peak |σ|",magnitude(b.peakStress/1e6)+" MPa")
            KeyValue("k / weight",b.stiffnessPerWeight.map { magnitude($0,places:1)+" m⁻¹" } ?? "—")
            KeyValue("Strength / weight",b.strengthPerWeight.map { magnitude($0) } ?? "—")
            Rule()
            KeyValue(b.load.support.label,loadLabel(b.load.force)+" N")
            KeyValue("At",millimetres(b.a))
            if b.load.distributed != 0 { KeyValue("Line",loadLabel(b.load.distributed)+" N/m") }
            if b.load.couple != 0 { KeyValue("Moment",loadLabel(b.load.couple)+" N·m") }
            if let challenge = variant?.challenge {
                Label(challenge.rawValue,systemImage:"flag.checkered").fontUI(12,.medium).foregroundStyle(i.green)
            }
            if !same { Hint("Different span or loading",warning:true) }
            if let warning = b.warnings.first { Hint(warning,warning:true) }
            if let variant {
                Button("Apply design") { store.applyVariant(b.input) }
                    .disabled(store.selected?.locked != false || b.input == beam.input)
                    .accessibilityLabel("Apply "+variant.name)
            } else {
                Button("Save variant") { store.saveVariant(b.input) }.buttonStyle(.borderedProminent)
                    .disabled(store.project.variants.contains { $0.input == b.input && $0.challenge == nil })
            }
        }.padding(13).background(i.panel,in:RoundedRectangle(cornerRadius:10))
            .overlay(RoundedRectangle(cornerRadius:10).stroke(variant == nil ? i.accent : i.edge,lineWidth:1))
            .accessibilityElement(children:.contain).accessibilityLabel(variant?.name ?? "Current beam")
    }
}

struct ChallengeView: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let beam: BeamSolution
    let sweep: Sweep
    var body: some View {
        let i = Ink(scheme)
        let game = store.challenge
        let valid = game.eligible(beam.input)
        let issues = game.spec.failures(beam)
        let score = game.score(beam,sweep:sweep)
        let record = store.project.variants.filter { $0.challenge == game }.compactMap { try? BeamSolution($0.input) }.min { $0.mass < $1.mass }
        ScrollView {
            VStack(alignment:.leading,spacing:15) {
                HStack {
                    Label(game.rawValue,systemImage:"flag.checkered").fontUI(22,.semibold)
                    Spacer()
                    if let prior = record {
                        Text("Best  "+number(game.score(prior,sweep:sweep),places:1)).fontUI(13,.semibold).foregroundStyle(i.green)
                    }
                }
                Hint("Design the lightest cantilever that stays within all six limits. Predict what happens when you move material away from the centre, then change the section in the inspector.")
                if valid {
                    HStack(spacing:18) {
                        SectionGlyph(size:beam.input.size).frame(width:110,height:99)
                        VStack(alignment:.leading,spacing:8) {
                            Text(beam.input.size.sectionTitle).fontUI(13,.semibold)
                            HStack(alignment:.firstTextBaseline) {
                                Text(number(score,places:1)).fontUI(34,.bold).monospacedDigit().foregroundStyle(score>0 ? i.green : i.orange)
                                Text("/ 100").fontUI(15,.medium).foregroundStyle(i.muted)
                            }
                            ProgressView(value:score,total:100).tint(score>0 ? i.green : i.orange).accessibilityLabel("Challenge score")
                        }
                    }.padding(18).background(i.panel,in:RoundedRectangle(cornerRadius:12))
                    if issues.isEmpty {
                        if let best = sweep.best {
                            Hint(score > 99.999999 ? "You found a lightest design on this grid." : "All checks pass. You can still remove " + massLabel(max(0,beam.mass-best.mass)) + " on this grid.")
                        }
                        let saved = store.project.variants.contains { $0.challenge == game && $0.input == beam.input }
                        Button(saved ? "Result saved" : "Save result") { store.saveVariant(beam.input,challenge:game) }
                            .buttonStyle(.borderedProminent).disabled(saved)
                    } else {
                        Hint("Improve " + issues.joined(separator:", ").lowercased() + " to earn points.",warning:true)
                    }
                } else {
                    Hint("This beam has a different span, material, load or grid. Use the starting beam to enter the challenge.",warning:true)
                    Button("Load starting beam") { store.applyVariant(game.input) }.disabled(store.selected?.locked != false)
                }
                VStack(spacing:11) {
                    line("Mass",massLabel(beam.mass),"≤ "+massLabel(game.spec.maxMass),"Mass")
                    line("Peak bend",millimetres(beam.peakDisplacement,places:3),"≤ "+millimetres(game.spec.maxDisplacement),"Deflection")
                    line("Peak stress",magnitude(beam.peakStress/1e6)+" MPa","≤ "+number(game.spec.maxStress/1e6)+" MPa","Stress")
                    line("Span / height",number(beam.span/beam.input.size.height),"≥ 10","L/h")
                    line("Bend / span",magnitude(100*beam.peakDisplacement/beam.span)+"%","≤ 5%","Small motion")
                    line("Peak strain",magnitude(beam.peakStrain*100,places:3)+"%","≤ 0.2%","Linear strain")
                }.padding(16).background(i.panel,in:RoundedRectangle(cornerRadius:12))
                Hint("A taller section raises the second moment of area. Try a thin web between two flanges. Watch the stress at the clamp and the displacement at the tip.")
                Button("See stress in Simulation") { store.workspace = .simulation; store.field = .stress }
            }.padding(20)
        }
    }
    private func line(_ name:String,_ current:String,_ limit:String,_ key:String) -> some View {
        let valid = store.challenge.eligible(beam.input)
        let ok = !store.challenge.spec.failures(beam).contains(key)
        let i = Ink(scheme)
        return HStack {
            Image(systemName:valid ? (ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill") : "circle")
                .foregroundStyle(valid ? (ok ? i.green : i.orange) : i.quiet)
                .accessibilityLabel(valid ? (ok ? "Pass" : "Outside limit") : "Inactive")
            Text(name)
            Spacer()
            Text(valid ? current : "—").monospacedDigit()
            Text(limit).monospacedDigit().frame(minWidth:95,alignment:.trailing).foregroundStyle(i.muted)
        }.fontUI(13,.medium).accessibilityElement(children:.combine)
    }
}
