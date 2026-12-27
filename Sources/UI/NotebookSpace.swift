import SwiftUI

struct NotebookSpace: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        @Bindable var store = store
        let i = Ink(scheme)
        let list = store.notebook.compactMap { try? $0.result() }
        let simulation = store.notebookSource == .simulated
        VStack(spacing:0) {
            HStack {
                Picker("Notebook source",selection:$store.notebookSource) {
                    ForEach(ReadingSource.allCases) { group in
                        Text(group.title+" · "+String(store.project.readings.filter { $0.source == group }.count)).tag(group)
                    }
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
                    .accessibilityLabel("Notebook source").accessibilityValue(store.notebookSource.title)
                Spacer()
                Text("\(store.project.readings.count) / 250").fontUI(12,.medium).foregroundStyle(i.muted)
            }.padding(.horizontal,17).frame(height:47).background(i.panel)
            Rule()
            GeometryReader { canvas in
                ScrollView {
                    VStack(alignment:.leading,spacing:14) {
                        Text("Experiment notebook").fontUI(21,.semibold)
                        if simulation {
                            Label("Simulated teaching data only. No physical measurements.",systemImage:"exclamationmark.triangle")
                                .fontUI(13,.semibold).foregroundStyle(i.orange)
                        }
                        if list.count != store.notebook.count {
                            Hint("At least one saved prediction could not be evaluated. Review the stored beam inputs.",warning:true)
                        } else if list.isEmpty {
                            empty(simulation)
                        } else {
                            let result = list[store.readingIndex.clamped(0,list.count-1)]
                            TrialDetails(row:result,compact:canvas.size.width < 565*store.textScale)
                            if let raw = result.reading.originalRow { Text(raw).textSelection(.enabled).fontUI(12,mono:true) }
                            MeasurementPlot(rows:list)
                            ResidualDiagram(rows:list)
                            NotebookTable(rows:list,compact:canvas.size.width < 560*store.textScale)
                            Hint("Residual = calibrated − predicted. Absolute percentage error uses |prediction| as the denominator and is undefined for zero prediction. Error bars use your symmetric bounds. Model uncertainty is excluded.")
                            if simulation { Hint("Each example uses 25%, 50%, 75% and 100% of the original loading and fixed offsets of −0.018, +0.009, −0.005 and +0.025 mm.") }
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(18)
                }
            }
        }.background(i.base)
    }

    private func empty(_ simulated: Bool) -> some View {
        let i = Ink(scheme)
        return VStack(alignment:.leading,spacing:18) {
            if let beam = store.beam {
                HStack(spacing:20) {
                    SectionGlyph(size:beam.input.size).frame(width:80,height:85)
                    VStack(alignment:.leading,spacing:7) {
                        Text(beam.input.size.sectionTitle).fontUI(14,.semibold)
                        KeyValue("Span",millimetres(beam.span))
                        KeyValue("Predicted peak",magnitude(beam.peakDisplacement*1000,places:4)+" mm")
                    }
                }.padding(16).background(i.panel,in:RoundedRectangle(cornerRadius:10))
                ForEach(beam.warnings,id:\.self) { Hint($0,warning:true) }
            }
            if !simulated {
                Text("Record a displacement").fontUI(17,.semibold)
                instruction(1,"Match the specimen","Use the same section, clear span, material and load as the selected beam. Choose a gauge station along the span.")
                instruction(2,"Calibrate the dial","Enter the unloaded zero, the raw reading and the scale factor. Enter the calibrated reading’s uncertainty in millimetres.")
                instruction(3,"Check the prediction","Save the trial in the inspector. Its residual and uncertainty will appear here, even after you edit the beam.")
                Rule()
            }
            Text("Try a simulated series").fontUI(16,.semibold)
            Hint("Explore four stepped loads with known offsets. Examples stay in their own tab and are marked as simulated in exports.")
            Button("Simulate four trials") { store.simulateReadings() }.disabled(store.beam==nil)
        }
    }
    private func instruction(_ n:Int, _ title:String, _ detail:String) -> some View {
        let i = Ink(scheme)
        return HStack(alignment:.top,spacing:13) {
            Text(String(n)).fontUI(13,.semibold).frame(width:26,height:26)
                .foregroundStyle(i.accent).background(i.selected,in:Circle())
            VStack(alignment:.leading,spacing:5) {
                Text(title).fontUI(14,.semibold)
                Hint(detail)
            }
        }.accessibilityElement(children:.combine)
    }
}

struct TrialDetails: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let row: TrialResult
    let compact:Bool
    var body: some View {
        let i = Ink(scheme)
        let r = row.reading, d = row.difference
        let simulated = r.source == .simulated
        return VStack(alignment:.leading,spacing:13) {
            HStack {
                Text(r.name).fontUI(15,.semibold).lineLimit(2)
                Spacer()
                Tool("Previous trial","chevron.left") { store.selectReading(store.readingIndex-1) }.disabled(store.readingIndex == 0)
                Text("\(store.readingIndex+1) / \(store.notebook.count)").fontUI(12,.medium,mono:true)
                Tool("Next trial","chevron.right") { store.selectReading(store.readingIndex+1) }.disabled(store.readingIndex+1 >= store.notebook.count)
                Tool("Remove trial","trash") { store.removeReading(r.id) }
            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(minimum:0),spacing:13,alignment:.leading),count:compact ? 2 : 4),alignment:.leading,spacing:14) {
                Metric("Prediction",magnitude(d.predicted*1e3,places:4),"mm")
                Metric(simulated ? "Simulated" : "Calibrated",magnitude(d.calibrated*1e3,places:4),"mm")
                Metric("Residual",displaySigned(d.residual*1e3,places:4),"mm",tint:d.compatible ? i.green : i.orange)
                Metric("Abs. error",d.percent.map { magnitude($0) } ?? "—",d.percent == nil ? "" : "%")
            }
            HStack(spacing:7) {
                Image(systemName:d.compatible ? "checkmark.circle" : "exclamationmark.circle")
                Text((d.compatible ? "Within " : "Outside ") + "±"+magnitude(d.bound*1e3,places:4)+" mm of the reading")
            }.fontUI(13,.medium).foregroundStyle(d.compatible ? i.green : i.orange)
            Rule()
            Text(r.specimen + "   ·   " + r.input.size.sectionTitle + "   ·   " + r.input.material.name).fontUI(12.5,.medium)
            Hint(r.input.load.support.label+"  ·  "+millimetres(row.beam.span)+" span  ·  "+loadLabel(r.input.load.force)+" N at "+millimetres(row.beam.a)+"  ·  Gauge at "+millimetres(row.location))
            if row.beam.load.couple != 0 || row.beam.load.distributed != 0 {
                Hint(loadLabel(row.beam.load.distributed)+" N/m along span   ·   "+loadLabel(row.beam.load.couple)+" N·m at end")
            }
            Hint("("+magnitude(r.raw*1e3,places:5)+" mm − "+magnitude(r.instrument.zero*1e3,places:5)+" mm) × "+number(r.instrument.gain,places:7))
            if r.input != store.beam?.input {
                Hint("This trial uses different inputs from the active selection.",warning:true)
                if store.beam != nil {
                    Button("Apply trial beam to selection") { store.applyVariant(r.input) }.disabled(store.selected?.locked != false)
                }
            }
            ForEach(row.beam.warnings,id:\.self) { Hint($0,warning:true) }
        }.padding(14).background(i.panel,in:RoundedRectangle(cornerRadius:10))
    }
}

struct ResidualDiagram: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let rows:[TrialResult]
    var body: some View {
        let i = Ink(scheme)
        let n = max(1,rows.count-1)
        let position = Binding<Double>(get:{ Double(store.readingIndex)/Double(n) },set:{ x in
            store.selectReading(Int((x*Double(n)).rounded()))
        })
        let data = rows.enumerated().map { k,row in V2(Double(k+1),row.difference.residual*1000) }
        let bars = rows.map { $0.difference.bound*1000 }
        return VStack(alignment:.leading,spacing:6) {
            HStack {
                Text("Signed residual  ·  mm").fontUI(13,.semibold)
                Spacer()
                Hint("Trial number →")
            }
            TracePlot(points:data,xUnit:"trial",yUnit:"mm",title:"Residual by trial",tint:i.green,
                      discrete:true,bounds:bars,fraction:position).frame(height:147)
        }.padding(14).background(i.panel,in:RoundedRectangle(cornerRadius:10))
    }
}

struct NotebookTable: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let rows:[TrialResult]
    let compact:Bool
    var body: some View {
        let i = Ink(scheme)
        LazyVStack(alignment:.leading,spacing:5) {
            if compact { PanelTitle("Trials · mm") }
            HStack {
                if !compact { Text("Trial").frame(maxWidth:.infinity,alignment:.leading) }
                column("Position")
                column("Predicted")
                column("Reading")
                column("± Bound")
            }.fontUI(11.5,.semibold).foregroundStyle(i.muted).padding(.horizontal,9)
            ForEach(Array(rows.enumerated()),id:\.element.id) { k,t in
                line(k,t)
            }
            Hint("All lengths in mm")
        }
    }
    private func line(_ index:Int,_ result:TrialResult) -> some View {
        let d = result.difference
        let title = String(index+1)+"  "+result.reading.name
        let chosen = index == store.readingIndex
        let detail = result.reading.source.title+", residual "+displaySigned(d.residual*1e3,places:4)+" millimetres"
        return Button { store.selectReading(index) } label: {
            VStack(alignment:.leading,spacing:5) {
                if compact { Text(title).fixedSize(horizontal:false,vertical:true) }
                HStack {
                    if !compact { Text(title).lineLimit(2).frame(maxWidth:.infinity,alignment:.leading) }
                    column(magnitude(result.location*1000))
                    column(magnitude(d.predicted*1000,places:4))
                    column(magnitude(d.calibrated*1000,places:4))
                    column(magnitude(d.bound*1000,places:4))
                }
            }.fontUI(12.5,.medium).monospacedDigit().padding(.horizontal,9).padding(.vertical,7).frame(minHeight:31).contentShape(Rectangle())
        }.buttonStyle(QuietStyle(active:chosen))
            .help(title)
            .accessibilityLabel(title+", "+detail)
            .accessibilityValue("Position "+millimetres(result.location)+", prediction "+millimetres(d.predicted,places:4)+", reading "+millimetres(d.calibrated,places:4)+", bound "+millimetres(d.bound,places:4))
            .accessibilityAddTraits(chosen ? .isSelected : [])
    }
    private func column(_ text:String) -> some View {
        Text(text).frame(minWidth:0,maxWidth:compact ? .infinity : 75*store.textScale,alignment:.trailing)
            .lineLimit(1).minimumScaleFactor(0.7)
    }
}
