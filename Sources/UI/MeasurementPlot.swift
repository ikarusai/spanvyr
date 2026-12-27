import SwiftUI
import UniformTypeIdentifiers

extension StudioStore {
    func importTable() {
        guard let part = selected, beam != nil else { return }
        let source = notebookSource
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.title = "Import "+source.title.lowercased()+" series for "+part.name
        panel.message = "Current beam and loads, one gauge station per row. Select Simulated first for synthetic data.\n"+MeasurementCSV.header
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let rows = try MeasurementCSV.parse(ProjectFile.readBytes(url),specimen:part,source:source)
            if transact("Import \(rows.count) \(source.title.lowercased()) readings",{ $0.project.readings += rows }) {
                selectedReading = rows.last?.id
            }
        } catch { self.error = error.localizedDescription }
    }
}

struct MeasurementPlot: View {
    let rows:[TrialResult]
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let i = Ink(scheme)
        let series = rows.map(\.difference)
        let low = min(0,series.map { min($0.predicted,$0.calibrated-$0.bound) }.min() ?? 0)
        let high = max(0,series.map { max($0.predicted,$0.calibrated+$0.bound) }.max() ?? 0)
        let span = max(high-low,1e-9)
        VStack(alignment:.leading,spacing:8) {
            Text("Observed vs predicted · mm").fontUI(14,.semibold)
            Canvas { ctx,size in
                let w = size.width-90, h = size.height-46
                func x(_ n:Double) -> Double { 62+w*(n-low)/span }
                func y(_ n:Double) -> Double { 14+h*(1-(n-low)/span) }
                func line(_ a:CGPoint,_ b:CGPoint,_ color:Color) {
                    var path = Path()
                    path.move(to:a); path.addLine(to:b)
                    ctx.stroke(path,with:.color(color),lineWidth:1)
                }
                for k in 0...4 {
                    let n = low+span*Double(k)/4
                    let label = Text(String(format:"%.4g",n*1000)).font(.system(size:11)).foregroundStyle(i.muted)
                    line(CGPoint(x:x(n),y:14),CGPoint(x:x(n),y:h+14),i.edge)
                    line(CGPoint(x:62,y:y(n)),CGPoint(x:62+w,y:y(n)),i.edge)
                    ctx.draw(label,at:CGPoint(x:x(n),y:h+28))
                    ctx.draw(label,at:CGPoint(x:54,y:y(n)),anchor:.trailing)
                }
                line(CGPoint(x:x(low),y:y(low)),CGPoint(x:x(low+span),y:y(low+span)),i.muted)
                for v in series {
                    let a = x(v.predicted), b = y(v.calibrated)
                    line(CGPoint(x:a,y:y(v.calibrated-v.bound)),CGPoint(x:a,y:y(v.calibrated+v.bound)),i.accent)
                    ctx.fill(Path(ellipseIn:CGRect(x:a-3,y:b-3,width:6,height:6)),with:.color(i.accent))
                }
            }.frame(height:230).accessibilityLabel("Calibrated observations against predictions. Values in the trial table.")
            Hint("Horizontal axis predicts displacement. Vertical axis shows the calibrated reading and supplied uncertainty. The diagonal marks agreement.")
        }.padding(14).background(i.panel)
    }
}
