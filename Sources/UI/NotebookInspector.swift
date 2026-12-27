import SwiftUI

struct NotebookTools: View {
    @Environment(StudioStore.self) private var store
    var compact:Bool
    var body: some View {
        Tool("Import CSV","square.and.arrow.down",help:"Import a numeric table into the active manual or simulated series") { store.importTable() }.disabled(store.beam == nil)
        Tool("Enter reading","square.and.pencil",words:true) {
            store.showInspector = true
            store.notebookSource = .manual
        }.disabled(store.beam == nil)
        Tool("Simulate four trials","chart.bar.xaxis",words:!compact,help:"Add four explicitly simulated trials at stepped loads") {
            store.simulateReadings()
        }.disabled(store.beam == nil)
        Tool("Load case","arrow.down.to.line",words:!compact) { store.workspace = .simulation }
    }
}

struct NotebookInspector: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        @Bindable var store = store
        VStack(alignment:.leading,spacing:0) {
            if let b = store.beam, let p = store.selected {
                PanelGroup("Active specimen") {
                    KeyValue(p.name,p.material.name)
                    KeyValue(b.load.support.label,millimetres(b.span))
                    KeyValue("Point",loadLabel(b.load.force)+" N at "+loadLabel(b.load.fraction*100)+"%")
                    if b.load.distributed != 0 { KeyValue("Line load",loadLabel(b.load.distributed)+" N/m") }
                    if b.load.couple != 0 { KeyValue("Moment",loadLabel(b.load.couple)+" N·m") }
                    Button("Change load") { store.workspace = .simulation }
                }
                if store.notebookSource == .simulated {
                    PanelGroup("Simulated series") {
                        Hint("Teaching example only. The gauge follows the predicted peak position with the point force, moment and distributed load stepped together.")
                        KeyValue("Load steps","25 / 50 / 75 / 100%")
                        KeyValue("Added bound","±0.010 mm")
                        Hint("The example offsets are fixed to show what a signed residual means. Manual measurements stay separate.")
                        Button("Enter a manual reading") { store.notebookSource = .manual }
                    }
                } else {
                PanelGroup("Manual reading") {
                    StudioInput(label:"Trial label, optional",value:store.readingDraft.name,placeholder:"Trial label (optional)",numeric:false,live:{ store.readingDraft.name = $0 })
                        .padding(.horizontal,7).frame(height:30)
                        .background(Ink(scheme).field,in:RoundedRectangle(cornerRadius:6))
                    field("Station",$store.readingDraft.position,"%")
                    field("Raw dial",$store.readingDraft.raw,"mm")
                    field("Zero",$store.readingDraft.zero,"mm")
                    field("Gain",$store.readingDraft.gain,"×")
                    field("Bound ±",$store.readingDraft.bound,"mm")
                    Hint("Positive down. Station runs from the left support to the right end. Enter an absolute bound after calibration.")
                    Rule()
                    if let f = parseEntry(store.readingDraft.position), (0...100).contains(f) {
                        KeyValue("Prediction",magnitude(b.at(b.span*f/100).displacement*1000,places:4)+" mm")
                    }
                    preview(specimen:p)
                    Hint("The form clears if the beam or load changes. Saved trials keep their inputs.")
                }
                }
                PanelGroup("Calibration",open:false) {
                    Hint("Displacement = (raw dial − zero) × gain. A gain of 1 uses the indicated units directly. Use the same sign convention for the unloaded zero and the raw value.")
                    Hint("Set ± from your instrument and procedure. A bound of 0 demands exact agreement and is rarely realistic.")
                }
            } else {
                EmptyPanel(icon:"ruler",title:"Choose a beam",text:"Select a uniform beam to add a trial. You can still review saved trials.")
                Button("Add beam") { store.add(.beam) }.padding()
            }
        }
    }
    private func field(_ label:String,_ value:Binding<String>,_ unit:String) -> some View {
        let i = Ink(scheme)
        return HStack {
            Text(label).fontUI(12.5).foregroundStyle(i.muted)
            Spacer()
            HStack(spacing:6) {
                StudioInput(label:spokenQuantity(label == "Bound ±" ? "Absolute uncertainty bound" : label,unit),
                            value:value.wrappedValue,placeholder:"Required",live:{ value.wrappedValue = $0 })
                Text(unit).fontUI(12).foregroundStyle(i.muted).frame(width:25).accessibilityHidden(true)
            }.padding(.horizontal,7).frame(width:137,height:30)
                .background(i.field,in:RoundedRectangle(cornerRadius:6))
        }
    }
    @ViewBuilder private func preview(specimen:Part) -> some View {
        let result = Result { try store.readingPreview().result() }
        switch result {
        case .success(let observation):
            let d = observation.difference
            KeyValue("Calibrated",magnitude(d.calibrated*1e3,places:4)+" mm")
            KeyValue("Residual",displaySigned(d.residual*1e3,places:4)+" mm")
            KeyValue("Absolute error",d.percent.map { magnitude($0)+"%" } ?? "Undefined")
            Button("Save manual reading") { store.record(observation.reading,expected:specimen.id) }
                .buttonStyle(.borderedProminent)
        case .failure(let e):
            if !store.readingDraft.raw.isEmpty && !store.readingDraft.bound.isEmpty { Hint(e.localizedDescription,warning:true) }
            Hint("A valid reading and bound enable saving.")
        }
    }
}
