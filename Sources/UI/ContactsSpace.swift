import SwiftUI

private enum InspectionFilter:String,Identifiable,CaseIterable {
    case all = "All pairs", issues = "Issues", touch = "Touching", clear = "Clear"
    var id:Self { self }
    func matches(_ pair:FitPair) -> Bool {
        switch self {
        case .all:true
        case .issues:pair.fails || pair.kind == .unknown
        case .touch:pair.kind == .touch
        case .clear:pair.kind == .clear
        }
    }
}

private extension FitKind {
    func tint(_ i:Ink) -> Color {
        switch self {
        case .overlap,.tight:i.red
        case .unknown:i.orange
        case .touch:i.muted
        case .clear:i.green
        }
    }
}

struct ContactsSpace:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var filter = InspectionFilter.all
    @State private var split = 0.40
    var body:some View {
        let i = Ink(scheme)
        GeometryReader { area in
            VStack(spacing:0) {
                Viewport().frame(maxWidth:.infinity,maxHeight:.infinity)
                FractionDivider(fraction:$split,height:area.size.height)
                VStack(spacing:0) {
                    if let report = store.inspected {
                        let compact = area.size.width < 650 || store.textScale > 1.1
                        HStack(spacing:8) {
                            Text("Interference").fontUI(15,.semibold)
                            Text(report.status).fontUI(11.5,.bold)
                                .foregroundStyle(report.status == "PASS" ? i.green : report.status == "FAIL" ? i.red : i.orange)
                            Spacer(minLength:4)
                            Picker("Filter pairs",selection:$filter) {
                                ForEach(InspectionFilter.allCases) { item in Text(item.rawValue).tag(item) }
                            }.labelsHidden().fixedSize()
                            Menu {
                                Button("Inspection summary · PDF…") { store.saveInspection("pdf") }
                                Button("All pairs · JSON…") { store.saveInspection("json") }
                                Button("All pairs · CSV…") { store.saveInspection("csv") }
                            } label: {
                                Label("Export",systemImage:"square.and.arrow.up").labelStyle(.iconOnly)
                            }.lowKeyMenu().accessibilityLabel("Export inspection")
                        }.padding(.horizontal,14).frame(minHeight:39)
                        HStack(spacing:10) {
                            Text("\(report.pairs.count) pairs")
                            Text("\(report.overlaps) overlaps").foregroundStyle(report.overlaps > 0 ? i.red : i.muted)
                            Text("\(report.insufficient) below limit").foregroundStyle(report.insufficient > 0 ? i.red : i.muted)
                            if !compact || report.unsupported == 0 { Text("\(report.touching) touching") }
                            if !compact || report.unsupported > 0 {
                                Text("\(report.unsupported) unsupported").foregroundStyle(report.unsupported > 0 ? i.orange : i.muted)
                            }
                            Spacer(minLength:0)
                        }.fontUI(11.7,.medium).foregroundStyle(i.muted).lineLimit(1).minimumScaleFactor(0.68)
                            .padding(.horizontal,14).padding(.bottom,8)
                        Rule()
                        let rows = filter == .all ? report.pairs : report.pairs.filter(filter.matches)
                        if rows.isEmpty {
                            EmptyPanel(icon:report.pairs.isEmpty ? "square.on.square" : "line.3.horizontal.decrease.circle",
                                       title:report.pairs.isEmpty ? "No pairs to inspect" : "No matching pairs",
                                       text:report.pairs.isEmpty ? "Choose two production instances." : "Choose All pairs to review the complete assembly.")
                                .frame(maxWidth:.infinity,maxHeight:.infinity)
                        } else {
                            ScrollView {
                                LazyVStack(spacing:0) {
                                    ForEach(rows) { p in
                                        InspectionRow(pair:p,first:report.instances[p.a].title,second:report.instances[p.b].title,compact:compact)
                                    }
                                }
                            }.id(filter)
                        }
                    } else if store.inspectionID != nil {
                        ProgressView("Measuring production pairs…").frame(maxWidth:.infinity,maxHeight:.infinity)
                    } else {
                        VStack(alignment:.leading,spacing:12) {
                            Text("Check assembly fit").fontUI(16,.semibold)
                            Hint(store.inspectionProblem ?? "Choose a scope and a minimum gap. Hidden production parts and pattern copies are included.",warning:store.inspectionProblem != nil)
                            Tool("Run inspection","play.fill",words:true,primary:true) { store.inspectFit() }
                        }.padding(18).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
                    }
                }.frame(height:area.size.height*split).background(i.panel)
            }
        }
        .onAppear { if store.inspected == nil && store.inspectionID == nil { store.inspectFit() } }
        .onChange(of:store.inspectionID) { _,id in if id != nil { filter = .all } }
        .onChange(of:filter) { _,next in
            if let p = store.activePair, !next.matches(p) { store.selectPair(nil) }
        }
    }
}

private struct InspectionRow:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let pair:FitPair
    let first,second:String
    let compact:Bool
    private func pairLabel(_ ink:Ink,_ active:Bool,_ result:String) -> some View {
        let color = pair.kind.tint(ink)
        return HStack(spacing:8) {
            Circle().fill(color).frame(width:7,height:7).accessibilityHidden(true)
            Text(first).fontUI(12.5,.medium).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)
            Image(systemName:"arrow.left.arrow.right").fontUI(10).foregroundStyle(ink.muted)
            Text(second).fontUI(12.5,.medium).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)
            Text(pair.kind.rawValue).fontUI(11.7,.semibold).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.72).frame(width:compact ? 82 : 96,alignment:.leading)
            Text(result).fontUI(12,mono:true).lineLimit(1).minimumScaleFactor(0.63).frame(width:compact ? 97 : 126,alignment:.trailing)
        }.padding(.horizontal,14).frame(height:34).background(active ? ink.selected : Color.clear)
            .contentShape(Rectangle())
    }
    var body:some View {
        let i = Ink(scheme), active = store.pairID == pair.id
        let result:String = pair.kind == .overlap ? magnitude(pair.common_mm3 ?? 0,places:5)+" mm³" : pair.distanceText
        let label:String = "Inspect \(first) and \(second)"
        let hint:String = "\(first) ↔ \(second) · \(pair.method)"
        let value:String = "\(pair.kind.rawValue) · \(result)"
        Button {
            store.selectPair(pair,isolate:store.pairOnly)
            store.showInspector = true
        } label: {
            pairLabel(i,active,result)
        }.buttonStyle(.plain).accessibilityLabel(label)
            .accessibilityValue(value).accessibilityAddTraits(active ? .isSelected : [])
            .help(hint)
        Rule()
    }
}

struct ContactsInspector:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var sectionVisible = false
    var body:some View {
        @Bindable var store = store
        let options = store.inspectionOptions
        let parts = store.project.parts.filter { !store.scene.tools.contains($0.id) }
        VStack(alignment:.leading,spacing:0) {
            PanelGroup("Inspection scope") {
                Picker("From",selection:Binding(get:{ options.first },set:{ id in
                    var settings = store.inspectionOptions
                    settings.first = id
                    if settings.second == id || id == nil { settings.second = nil }
                    store.inspectionOptions = settings
                })) {
                    Text("Whole assembly").tag(nil as UUID?)
                    ForEach(parts) { item in Text(item.name).tag(Optional(item.id)) }
                }
                if let first = options.first {
                    Picker("Against",selection:$store.inspectionOptions.second) {
                        Text("All others").tag(nil as UUID?)
                        ForEach(parts.filter { $0.id != first }) { item in Text(item.name).tag(Optional(item.id)) }
                    }
                }
                NumberRow("Minimum gap",options.minimum_mm,by:0.1) { value in
                    guard (0...100000).contains(value) else { store.error = "Use a gap from 0 to 100,000 mm."; return }
                    store.inspectionOptions.minimum_mm = value
                }
                if SolidKernel.available {
                    Toggle("Use OCCT when needed",isOn:$store.inspectionOptions.kernel).fontUI(12)
                } else { Hint("Native measurements only. Unresolved pairs are marked unsupported.") }
                Hint("Zero allows contact. A positive minimum also flags touching faces. Hidden parts count, Boolean tools do not.")
                HStack {
                    if store.inspectionID != nil {
                        Tool("Stop inspection","stop.fill",words:true) { store.clearInspection() }
                    } else {
                        Tool("Run inspection","play.fill",words:true,primary:true) { store.inspectFit() }
                        Spacer()
                        Tool("Use selected part","scope",help:"Inspect selected component against all others") {
                            var settings = store.inspectionOptions
                            settings.first = store.selection
                            settings.second = nil
                            store.inspectionOptions = settings
                        }.disabled(!parts.contains { $0.id == store.selection })
                    }
                }
            }
            if let report = store.inspected {
                if let p = store.activePair {
                    PanelGroup("Selected pair") {
                        part(report.instances[p.a],.coral)
                        part(report.instances[p.b],.cobalt)
                        Rule().padding(.vertical,2)
                        Text(p.kind.rawValue).fontUI(14,.semibold).foregroundStyle(p.kind.tint(Ink(scheme)))
                        KeyValue("Surface gap",p.distanceText)
                        if let volume = p.common_mm3 { KeyValue("Shared volume",magnitude(volume,places:5)+" mm³") }
                        Hint(p.method,warning:p.kind == .unknown)
                        if let box = p.box {
                            Tool("Section detail","square.split.2x1",words:true) { sectionVisible = true }
                                .sheet(isPresented:$sectionVisible) {
                                    InterferenceSection(section:box,first:report.instances[p.a].title,second:report.instances[p.b].title)
                                        .environment(store)
                                }
                        }
                        Toggle("Isolate pair",isOn:Binding(get:{ store.pairOnly },set:{ store.selectPair(p,isolate:$0) })).fontUI(13)
                        Button("Show all conflicts") { store.selectPair(nil) }
                    }
                } else {
                    PanelGroup("Assembly") {
                        KeyValue("Production copies",String(report.instances.count))
                        KeyValue("Total pairs",String(report.pairs.count))
                        KeyValue("Overlaps",String(report.overlaps))
                        KeyValue("Below minimum",String(report.insufficient))
                        KeyValue("Unsupported",String(report.unsupported))
                        Hint("Select a pair for its gap, shared volume and measurement method. A ≥ value is a lower bound.")
                    }
                }
                PanelGroup("Review") {
                    Tool("Edit parameters","function",words:true) { store.workspace = .parameters }
                    Hint("Inspection uses nominal, undeformed solids. Check tolerances separately. OCCT operations use model tolerances.")
                    Text(report.revision.prefix(12)).fontUI(11,mono:true).foregroundStyle(Ink(scheme).muted).help(report.revision)
                }
            }
        }
    }
    private func part(_ instance:FitAudit.Instance,_ finish:Finish) -> some View {
        Button { store.select(instance.part) } label: {
            HStack(spacing:7) {
                Circle().fill(Color(rgb:finish.rgb)).frame(width:10,height:10)
                Text(instance.title).fontUI(13,.medium)
                if instance.hidden { Image(systemName:"eye.slash").fontUI(11) }
                Spacer(minLength:0)
                Image(systemName:"sidebar.left").fontUI(11)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).help("Select "+instance.title+" in Components")
    }
}
