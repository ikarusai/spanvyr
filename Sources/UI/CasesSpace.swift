import SwiftUI

struct CasesSpace:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let i = Ink(scheme)
        GeometryReader { area in
            ScrollView {
                VStack(alignment:.leading,spacing:15) {
                    HStack(spacing:8) {
                        Text("Load envelope").fontUI(20,.semibold)
                        Spacer(minLength:0)
                        if let p = store.selected, p.canStudyBeam {
                            Menu("Export") {
                                Button("Load envelope · PDF…") { store.saveCaseReport("pdf") }
                                Button("Cases and stations · JSON…") { store.saveCaseReport("json") }
                                Button("Case summary · CSV…") { store.saveCaseReport("csv") }
                            }.fixedSize()
                        }
                    }
                    if let p = store.selected, let envelope = try? LoadEnvelope(p) {
                        let compact = area.size.width < 650 || store.textScale > 1.1
                        HStack(spacing:6) {
                            Text(p.name).fontUI(13,.semibold).lineLimit(1)
                            Text("· "+millimetres(envelope.span)+" · "+p.material.name).fontUI(12.5).foregroundStyle(i.muted).lineLimit(1)
                            Spacer(minLength:0)
                            if !compact { Text("Euler–Bernoulli").fontUI(12).foregroundStyle(i.muted) }
                        }
                        EnvelopeSummary(envelope:envelope)
                        EnvelopeChart(envelope:envelope,compact:compact)
                            .frame(height:min(390,max(compact ? 253 : 241,area.size.height*0.40)))
                        CaseComparison(envelope:envelope,compact:compact)
                        if envelope.rows.count == 1 {
                            Hint("Duplicate Primary to compare independent loads. A multi-case check needs at least one additional case.")
                        }
                        ForEach(Array(envelope.warnings.enumerated()),id:\.offset) { _,warning in Hint(warning,warning:true) }
                        Hint("Each case is solved independently. The band spans signed responses at each station. Peaks use analytical critical positions. Contact and self-weight are excluded.")
                    } else {
                        EmptyPanel(icon:"chart.xyaxis.line",title:"Select a straight beam",
                                   text:store.study.problem ?? "Load envelopes require a constant cross section.")
                        ForEach(store.project.parts.filter(\.canStudyBeam)) { p in
                            Button("Compare "+p.name) { store.select(p.id) }
                        }
                        Tool("Add beam","plus",words:true,primary:true) { store.add(.beam) }
                    }
                }.padding(area.size.width < 560 ? 14 : 20)
            }
        }.background(i.panel)
    }
}

private struct EnvelopeSummary:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let envelope:LoadEnvelope
    var body:some View {
        let i = Ink(scheme)
        HStack(spacing:0) {
            ForEach(EnvelopeField.allCases) { field in
                let peak = envelope.peak(field)
                if field != .displacement { Rule(vertical:true).frame(height:72) }
                Button {
                    store.activeCase = peak.name
                    store.envelopeField = field
                    store.probe = (peak.x_mm/(envelope.span*1000)).clamped(0,1)
                } label: {
                    VStack(alignment:.leading,spacing:5) {
                        PanelTitle("Peak "+field.rawValue)
                        HStack(alignment:.firstTextBaseline,spacing:4) {
                            Text(magnitude(peak.value,places:5)).fontUI(19,.semibold,mono:true).lineLimit(1).minimumScaleFactor(0.60)
                            Text(field.unit).fontUI(11.5).foregroundStyle(i.muted)
                        }
                        Text(peak.name).fontUI(12,.medium).foregroundStyle(i.accent).lineLimit(1)
                        Text("x = "+number(peak.x_mm,places:3)+" mm").fontUI(11.5).foregroundStyle(i.muted).lineLimit(1).minimumScaleFactor(0.7)
                    }.padding(.horizontal,10).padding(.vertical,10).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                }.buttonStyle(.plain).help("Inspect "+peak.name+" at its peak "+field.rawValue.lowercased())
                    .accessibilityLabel("Inspect peak "+field.rawValue)
                    .accessibilityValue("\(peak.name), \(entryLabel(peak.value)) \(field.unit) at \(entryLabel(peak.x_mm)) millimetres")
            }
        }.background(i.base,in:RoundedRectangle(cornerRadius:7))
    }
}

private struct CaseComparison:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let envelope:LoadEnvelope
    let compact:Bool
    var body:some View {
        let i = Ink(scheme)
        VStack(spacing:0) {
            HStack(spacing:7) {
                Text("Case").frame(maxWidth:.infinity,alignment:.leading)
                Text("Factor").frame(width:50,alignment:.trailing)
                Text("mm").frame(width:67,alignment:.trailing)
                Text("MPa").frame(width:67,alignment:.trailing)
                if !compact {
                    Text("Left N").frame(width:69,alignment:.trailing)
                    Text("Right N").frame(width:69,alignment:.trailing)
                }
            }.fontUI(11.5,.medium).foregroundStyle(i.muted).padding(.horizontal,10).frame(height:28)
            ForEach(envelope.rows) { row in
                let b = row.solution
                let active = row.id == store.activeCase
                Rule()
                Button { store.activeCase = row.id; store.showInspector = true } label: {
                    HStack(spacing:7) {
                        Image(systemName:b.warnings.isEmpty ? (active ? "largecircle.fill.circle" : "circle") : "exclamationmark.triangle.fill")
                            .foregroundStyle(b.warnings.isEmpty ? (active ? i.accent : i.muted) : i.orange).fontUI(12)
                        Text(row.id).fontUI(13,active ? .semibold : .medium).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)
                        cell(row.definition.factor,50)
                        cell(b.peakDisplacement*1000,67)
                        cell(b.peakStress/1e6,67)
                        if !compact { cell(b.leftReaction,69); cell(b.rightReaction,69) }
                    }.padding(.horizontal,10).frame(minHeight:36).contentShape(Rectangle())
                        .background(active ? i.selected : Color.clear)
                }.buttonStyle(.plain).accessibilityLabel("Select case "+row.id).accessibilityAddTraits(active ? .isSelected : [])
                    .accessibilityValue("Factor \(row.definition.factor), travel \(entryLabel(b.peakDisplacement*1000)) millimetres, stress \(entryLabel(b.peakStress/1e6)) MPa")
            }
        }
    }
    private func cell(_ value:Double,_ width:Double) -> some View {
        Text(number(value,places:4) == "0" && value != 0 ? magnitude(value) : number(value,places:4))
            .fontUI(12,mono:true).lineLimit(1).minimumScaleFactor(0.67).frame(width:width,alignment:.trailing).help(entryLabel(value))
    }
}

struct CasesInspector:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let i = Ink(scheme)
        VStack(alignment:.leading,spacing:0) {
            if let p = store.selected, let c = store.selectedLoad {
                let primary = c.name == NamedLoad.baseName
                let names = [NamedLoad.baseName]+p.scenarios.map(\.name)
                HStack(spacing:6) {
                    Picker("Active case",selection:Binding(get:{ c.name },set:{ store.activeCase = $0 })) {
                        ForEach(names,id:\.self) { item in Text(item).tag(item) }
                    }.labelsHidden()
                    Tool("New case","plus",help:"Duplicate selected case") { store.addCase() }.disabled(p.locked || names.count >= 17)
                    Tool("Remove case","minus") { store.deleteCase(c.name) }.disabled(primary || p.locked)
                }.padding(12)
                if p.locked { Hint("Unlock the beam to edit a case.",warning:true).padding(.horizontal,14).padding(.bottom,10) }
                PanelGroup("Load definition") {
                    if !primary {
                        EditText("Case name",c.name) { text in store.updateLoad(c.name) { $0.name = text } }
                        NumberRow("Load factor",c.factor,"×",by:0.05) { n in store.updateLoad(c.name) { $0.factor = n } }
                    }
                    ChoiceRow("Support") {
                        StudioChoice(label:"Case support",selection:c.load.support,options:Supports.allCases.map { ($0,$0.label) }) { support in
                            store.updateLoad(c.name) { $0.load.support = support }
                        }
                    }
                    NumberRow("Point force",c.load.force,"N") { n in store.updateLoad(c.name) { $0.load.force = n } }
                    NumberRow("Position",c.load.fraction*100,"%") { n in store.updateLoad(c.name) { $0.load.fraction = n/100 } }
                    NumberRow("Line load",c.load.distributed,"N/m") { n in store.updateLoad(c.name) { $0.load.distributed = n } }
                    NumberRow("End moment",c.load.couple,"N·m",by:0.1) { n in store.updateLoad(c.name) { $0.load.couple = n } }
                    Hint("Positive forces act down. Positive end moments act clockwise. The factor scales all three loads.")
                }.disabled(p.locked)
                if let b = try? LoadEnvelope(p).rows.first(where:{ $0.id == c.id })?.solution {
                    PanelGroup("Factored response") {
                        KeyValue("Point force",loadLabel(b.load.force)+" N")
                        KeyValue("Line load",loadLabel(b.load.distributed)+" N/m")
                        KeyValue("End moment",loadLabel(b.load.couple)+" N·m")
                        Rule()
                        KeyValue("Left reaction",displaySigned(b.leftReaction,places:4)+" N")
                        if b.load.support == .simple { KeyValue("Right reaction",displaySigned(b.rightReaction,places:4)+" N") }
                        else { KeyValue("Fixed moment",displaySigned(b.rootMoment,places:4)+" N·m") }
                        ForEach(b.warnings,id:\.self) { warning in Hint(warning,warning:true) }
                        Tool(primary ? "View in 3D" : "Make primary","cube",words:true,primary:true) { store.showCaseInStudy() }
                            .disabled(!primary && p.locked)
                        if !primary { Hint("Replaces Primary with these factored loads and saves its previous values as another case. Python inputs update too.") }
                    }
                }
            } else {
                EmptyPanel(icon:"chart.xyaxis.line",title:"No study beam",text:"Select a straight beam in Components to edit its loads.")
            }
        }.background(i.panel)
    }
}
