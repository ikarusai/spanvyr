import SwiftUI

struct DesignStudyInspector:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        @Bindable var lab = store.lab
        let inputs = store.book.variables.filter { $0.literal != nil }
        VStack(alignment:.leading,spacing:0) {
            PanelGroup("Study inputs") {
                Picker("Compare",selection:Binding(get:{ lab.plan.parameter },set:{ name in
                    lab.choose(inputs.first { $0.name == name })
                })) {
                    Text("Configurations").tag(nil as String?)
                    ForEach(inputs) { variable in Text(variable.name).tag(Optional(variable.name)) }
                }.fontUI(12.5)
                if let parameter = lab.plan.parameter {
                    KeyValue("Current value",store.book.variables.first(where:{ $0.name == parameter })?.expression ?? "Missing")
                    NumberRow("From",lab.plan.lower,"") { lab.plan.lower = $0 }
                    NumberRow("Through",lab.plan.upper,"") { lab.plan.upper = $0 }
                    Stepper("Samples  \(lab.plan.samples)",value:$lab.plan.samples,in:2...41).fontUI(13)
                    Hint("Use the same units as the input. Both ends are included.")
                } else if store.book.presets.isEmpty {
                    Hint("Save a configuration in Parameters or choose a numeric input.")
                } else {
                    KeyValue("Configurations",String(store.book.presets.count))
                    Hint("Each saved input set uses the current formulas, materials and requirements.")
                }
                Toggle("Check interference",isOn:Binding(get:{ lab.plan.minimum_mm != nil },set:{ lab.plan.minimum_mm = $0 ? 0 : nil })).fontUI(13)
                if let limit = lab.plan.minimum_mm {
                    NumberRow("Minimum gap",limit,by:0.1) { lab.plan.minimum_mm = $0 }
                    if SolidKernel.available {
                        Toggle("Use OCCT for fit",isOn:$lab.plan.kernel).fontUI(12)
                    }
                }
                HStack {
                    if lab.running {
                        Tool("Stop study","stop.fill",words:true) { lab.clear() }
                    } else {
                        Tool("Evaluate study","play.fill",words:true,primary:true) { lab.run(store.project,store.scene) }
                            .disabled(inputs.isEmpty && store.book.presets.isEmpty)
                    }
                    Spacer(minLength:4)
                    Tool("Edit inputs","function") { store.workspace = .parameters }
                }
            }
            if let study = lab.result, let row = lab.active {
                DesignPointInspector(study:study,row:row)
            } else {
                PanelGroup("Selection rule") {
                    Hint("The study ranks passing designs by total modeled mass, including hidden copies. The first sample wins an exact tie.")
                    Hint("Unsupported or failing rows stay visible. The document stays unchanged until you apply a passing sample.")
                }
            }
        }
    }
}

private struct DesignPointInspector:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let study:DesignStudy
    let row:DesignPoint
    var body:some View {
        let i = Ink(scheme)
        PanelGroup("Selected design") {
            HStack {
                Text(row.input.label).fontUI(15,.semibold).lineLimit(2)
                Spacer(minLength:2)
                Text(row.status).fontUI(11.5,.bold).foregroundStyle(row.status == "PASS" ? i.green : row.status == "FAIL" ? i.red : i.orange)
            }
            if let mass = row.mass_g {
                KeyValue("Assembly",massLabel(mass/1000))
                KeyValue("Change",displaySigned(mass-study.baseline_g,places:3)+" g")
            }
            if let fit = row.inspection {
                KeyValue("Fit",fit.status+" · \(fit.pairs) pairs")
            }
            Hint(row.summary,warning:row.status != "PASS")
            Tool("Apply sample","checkmark",words:true,primary:true) { store.applyDesignPoint() }
                .disabled(row.status != "PASS" || row.revision == study.revision)
            if let revision = row.revision {
                Text(revision.prefix(12)).fontUI(11,mono:true).foregroundStyle(i.muted).help(revision)
            }
        }
        if !row.checks.isEmpty {
            PanelGroup("Current → sample") {
                ForEach(row.checks) { r in
                    let original = study.baselineChecks.first(where:{ $0.id == r.id })
                    VStack(alignment:.leading,spacing:4) {
                        Text(r.id).fontUI(12.5,.medium).foregroundStyle(r.status == "PASS" ? i.green : r.status == "FAIL" ? i.red : i.orange)
                        Text(change(original?.actual,r.actual,r.unit)).fontUI(12,mono:true)
                        if r.status != "PASS" { Hint(r.explanation,warning:true) }
                    }.accessibilityElement(children:.combine)
                }
            }
        }
        if let values = row.values {
            PanelGroup("Input values",open:false) {
                ForEach(values.keys.sorted(),id:\.self) { key in
                    KeyValue(key,entryLabel(values[key] ?? 0))
                }
                if let methods = row.massMethods { Hint(methods.joined(separator:" · ")) }
            }
        }
    }
    private func change(_ first:Double?,_ second:Double?,_ unit:String) -> String {
        func label(_ x:Double?) -> String { x.map { magnitude($0,places:5) } ?? "—" }
        return "\(label(first)) → \(label(second)) \(unit)"
    }
}
