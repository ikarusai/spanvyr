import SwiftUI
import UniformTypeIdentifiers

extension StudioStore {
    func runChecks() {
        workspace = .verify
        do {
            let report = try Verification(project,scene)
            record(report.status+" · "+String(report.results.count)+" checks · "+String(report.revision.prefix(12)))
            for item in report.results { record(item.status+" · "+item.id+" · "+item.comparison) }
        } catch { self.error = error.localizedDescription }
    }
    func saveChecks(_ markdown:Bool) {
        saveArtifact("Checks",markdown ? "md" : "json") { try checkReport(markdown:markdown) }
    }
    func checkReport(markdown:Bool) throws -> Data {
        let report = try Verification(project,scene)
        return markdown ? Data(report.markdown.utf8) : try jsonBytes(report)
    }
}

struct RequirementsSpace: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var expanded:String?
    @State private var issuesOnly = false
    private func color(_ status:String) -> Color {
        let i = Ink(scheme)
        return status == "PASS" ? i.green : status == "FAIL" ? i.red : i.orange
    }
    private func checkRow(_ row:CheckResult) -> some View {
        let i = Ink(scheme)
        let label = "Inspect check "+row.id
        let spoken = row.status+" · "+row.comparison+" "+row.unit
        return Button {
            expanded = expanded == row.id ? nil : row.id
            if store.project.part(row.requirement.part) != nil { store.select(row.requirement.part) }
        } label: {
            VStack(alignment:.leading,spacing:7) {
                HStack {
                    Image(systemName:row.status == "PASS" ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    Text(row.status).fontUI(11,.bold)
                    Text(row.id).foregroundStyle(i.label).fontUI(14,.semibold)
                    Spacer()
                    Image(systemName:expanded == row.id ? "chevron.up" : "chevron.down").fontUI(11)
                }.foregroundStyle(color(row.status))
                Text(row.comparison+" "+row.unit).fontUI(13,mono:true)
                if row.status != "PASS" || expanded == row.id { Hint(row.explanation,warning:row.status != "PASS") }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(13).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label)
            .accessibilityValue(spoken)
    }
    var body: some View {
        let i = Ink(scheme)
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                HStack {
                    Text("Design requirements").fontUI(20,.semibold)
                    Spacer()
                    Menu("Report") {
                        Button("Save JSON…") { store.saveChecks(false) }
                        Button("Save Markdown…") { store.saveChecks(true) }
                        Button("Copy Markdown") {
                            do {
                                let text = try Verification(store.project,store.scene).markdown
                                store.copyText(text,description:"checks")
                            } catch { store.error = error.localizedDescription }
                        }
                    }.fixedSize()
                }
                if let report = try? Verification(store.project,store.scene) {
                    HStack {
                        Text(report.status).foregroundStyle(color(report.status)).fontUI(13,.bold)
                        Text("\(report.results.filter { $0.status == "PASS" }.count) of \(report.results.count) passed").fontUI(13,.medium)
                        Spacer()
                        Text(report.revision.prefix(12)).fontUI(12,mono:true).foregroundStyle(i.muted).help(report.revision)
                        Tool("Issues only","line.3.horizontal.decrease.circle",active:issuesOnly,words:store.textScale<1.1) { issuesOnly.toggle() }
                    }
                    if report.results.isEmpty {
                        Hint("No requirements yet. Select a component and add a limit below, or open Beam fixture from Example Projects.")
                    } else if issuesOnly && report.status == "PASS" {
                        Hint("All checks passed. Turn off Issues only to review the measurements.")
                    }
                    VStack(spacing:0) {
                        ForEach(report.results.filter { !issuesOnly || $0.status != "PASS" }) { row in
                            Rule()
                            checkRow(row)
                            if expanded == row.id {
                                RequirementDetails(row:row).padding(.horizontal,13).padding(.bottom,14)
                            }
                        }
                    }.background(i.bar)
                    AddRequirement()
                    Hint(report.scope)
                    if let b = store.beam {
                        KeyValue("Selected beam",b.input.material.name+" · "+number(b.mass*1000)+" g")
                        KeyValue(b.load.support.label,number(b.load.force)+" N at "+millimetres(b.a))
                        Hint("Peak displacement uses analytical critical stations. For a cantilever with only a tip force, δ = PL³ / (3EI). Open Simulation for the full load case.")
                    }
                } else { Hint("Cannot encode this revision. No checks accepted.",warning:true) }
            }.padding(20)
        }.background(i.base)
    }
}

struct RequirementDetails: View {
    @Environment(StudioStore.self) private var store
    let row:CheckResult
    func update(_ field:WritableKeyPath<Requirement,Double>,_ value:Double) {
        store.transact("Edit requirement") { s in
            if let index = s.project.requirements?.firstIndex(where:{ $0.id == row.id }) { s.project.requirements?[index][keyPath:field] = value }
        }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            Hint((row.requirement.metric.worldAxis != nil ? "Assembly" : store.project.part(row.requirement.part)?.name ?? "Missing component")+" · "+row.method)
            EditText("Requirement name",row.id) { name in
                store.transact("Rename requirement") { s in
                    if let index = s.project.requirements?.firstIndex(where:{ $0.id == row.id }) { s.project.requirements?[index].id = name }
                }
            }
            NumberRow("Expected",row.requirement.expected,row.unit,by:0.1) { update(\.expected,$0) }
            NumberRow("Tolerance",row.requirement.tolerance,row.unit,by:0.001) { update(\.tolerance,$0) }
            Button("Remove requirement",role:.destructive) {
                store.transact("Remove requirement") { $0.project.requirements?.removeAll { $0.id == row.id } }
            }
        }
    }
}

struct AddRequirement: View {
    @Environment(StudioStore.self) private var store
    @State private var metric = MetricID.mass
    @State private var limit = 50.0
    @State private var tolerance = 0.0
    @State private var name = ""
    @State private var other:UUID?
    @State private var hole:UUID?
    var body: some View {
        if let p = store.selected {
            DisclosureGroup("Add requirement · "+p.name) {
                VStack(alignment:.leading,spacing:10) {
                    TextField("Requirement name (optional)",text:$name).textFieldStyle(.roundedBorder).accessibilityLabel("New requirement name")
                    Picker("Quantity",selection:$metric) {
                        ForEach(MetricID.allCases,id:\.self) { Text($0.title).tag($0) }
                    }
                    NumberRow("Expected "+metric.relation,limit,metric.unit) { limit = $0 }
                    NumberRow("Tolerance",tolerance,metric.unit,by:0.001) { tolerance = $0 }
                    if metric == .clearance {
                        Picker("Other",selection:$other) {
                            Text("Choose component").tag(nil as UUID?)
                            ForEach(store.project.parts.filter { $0.id != p.id }) { Text($0.name).tag(Optional($0.id)) }
                        }
                    }
                    let holes = p.activeFeatures.filter { $0.kind == .hole }
                    let isHole = [.holeDiameter,.holeU,.holeV].contains(metric)
                    if isHole {
                        Picker("Hole",selection:$hole) {
                            Text("Choose feature").tag(nil as UUID?)
                            ForEach(holes) { Text($0.summary+" · "+String($0.id.uuidString.prefix(6))).tag(Optional($0.id)) }
                        }
                    }
                    Button("Add check") {
                        let key = name.trimmingCharacters(in:.whitespacesAndNewlines)
                        if store.transact("Add requirement",{ state in
                            var list = state.project.requirements ?? []
                            var n = list.count+1
                            while list.contains(where:{ $0.id == metric.rawValue+" \(n)" }) { n += 1 }
                            let op = isHole ? holes.first(where:{ $0.id == hole }) : nil
                            list.append(Requirement(id:key.isEmpty ? metric.rawValue+" \(n)" : key,part:metric.worldAxis == nil ? p.id : state.project.id,metric:metric,expected:limit,tolerance:tolerance,other:metric == .clearance ? other : nil,feature:op?.id,axis:op?.axis))
                            state.project.requirements = list
                        }) { name = "" }
                    }
                }.padding(.vertical,10)
            }.id(p.id)
        }
    }
}

private extension MetricID {
    var title:String {
        switch self {
        case .length: "Length"
        case .width: "Width"
        case .height: "Height"
        case .mass: "Component mass"
        case .deflection: "Primary peak travel"
        case .caseTravel: "Worst travel across cases"
        case .caseStress: "Worst stress across cases"
        case .clearance: "Clearance"
        case .holeDiameter: "Hole diameter"
        case .holeU: "Hole centre U"
        case .holeV: "Hole centre V"
        case .assemblyX: "Assembly span X"
        case .assemblyY: "Assembly span Y"
        case .assemblyZ: "Assembly span Z"
        }
    }
}
