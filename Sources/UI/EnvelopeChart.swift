import SwiftUI

struct EnvelopeChart:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.studioScale) private var scale
    let envelope:LoadEnvelope
    let compact:Bool
    private let left = 65.0, right = 24.0
    var body:some View {
        @Bindable var store = store
        let i = Ink(scheme), field = store.envelopeField
        let index = envelope.rows.firstIndex(where:{ $0.id == store.activeCase }) ?? 0
        let probe = store.probe.clamped(0,1), x = probe * envelope.span
        let readouts = envelope.rows.map { field.station($0.solution.at(x)) }
        let display = magnitude(readouts[index],places:5)+" "+field.unit
        let band = magnitude(readouts.min() ?? 0,places:4)+" … "+magnitude(readouts.max() ?? 0,places:4)+" "+field.unit
        let series = EnvelopeSeries(envelope,field)
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:7) {
                if !compact {
                    Text(field.rawValue+" · "+field.unit).fontUI(13.5,.semibold)
                    Spacer(minLength:4)
                }
                Picker("Response",selection:$store.envelopeField) {
                    ForEach(EnvelopeField.allCases) { f in Text(f.rawValue).tag(f) }
                }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:compact ? .infinity : 275)
            }
            HStack(spacing:6) {
                Capsule().fill(i.accent).frame(width:17,height:3)
                Text(envelope.rows[index].id).fontUI(12,.semibold).lineLimit(1)
                Text(display).fontUI(12,.medium,mono:true).foregroundStyle(i.accent).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength:0)
                Text("x = "+number(x*1000,places:2)+" mm").fontUI(12,mono:true).lineLimit(1)
            }
            GeometryReader { area in
                Canvas { ctx,size in
                    draw(&ctx,size,series,index,probe,readouts[index],i)
                }.contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance:0).onChanged { point in
                        store.probe = ((point.location.x-left)/max(1,area.size.width-left-right)).clamped(0,1)
                    })
                    .accessibilityElement().accessibilityLabel("Inspect signed "+field.rawValue.lowercased())
                    .accessibilityValue("Station \(number(x*1000,places:3)) mm. \(envelope.rows[index].id) \(display). Range \(band)")
                    .accessibilityAdjustableAction { direction in
                        store.probe = (probe + (direction == .increment ? 0.01 : -0.01)).clamped(0,1)
                    }
            }
            HStack(spacing:6) {
                Rectangle().fill(i.accent.opacity(0.23)).frame(width:15,height:10)
                Text("Range").fontUI(11.5,.medium)
                Text(band).fontUI(11.5,mono:true).lineLimit(1).minimumScaleFactor(0.73)
                Spacer(minLength:0)
                Text(compact ? "x · mm" : "Drag to probe  ·  x in mm").fontUI(11.5)
            }.foregroundStyle(i.muted)
        }
    }
    private func draw(_ ctx:inout GraphicsContext,_ size:CGSize,_ data:EnvelopeSeries,_ selected:Int,
                      _ probe:Double,_ value:Double,_ ink:Ink) {
        let width = max(1,size.width-left-right), height = max(1,size.height-39)
        let bottom = height+11
        func point(_ x:Double,_ y:Double) -> CGPoint {
            CGPoint(x:left+x*width,y:bottom-height*(y-data.floor)/(data.step*Double(data.ticks)))
        }
        func label(_ n:Double) -> Text {
            Text(String(format:"%.4g",n)).font(.system(size:10.8*scale,design:.monospaced)).foregroundStyle(ink.muted)
        }
        for j in 0...data.ticks {
            let y = data.floor+data.step*Double(j)
            let pos = point(0,y)
            let baseline = abs(y) < data.step*0.001
            var line = Path()
            line.move(to:pos)
            line.addLine(to:point(1,y))
            ctx.stroke(line,with:.color(baseline ? ink.quiet.opacity(0.65) : ink.edge),lineWidth:baseline ? 1 : 0.7)
            ctx.draw(label(baseline ? 0 : y),at:CGPoint(x:left-7,y:pos.y),anchor:.trailing)
        }
        for j in 0...4 {
            let u = Double(j)/4
            let p = point(u,data.floor)
            var grid = Path()
            grid.move(to:p)
            grid.addLine(to:CGPoint(x:p.x,y:11))
            ctx.stroke(grid,with:.color(ink.edge),lineWidth:0.7)
            ctx.draw(label(u*envelope.span*1000),at:CGPoint(x:p.x,y:p.y+15))
        }
        func plot(_ values:[Double]) -> Path {
            var path = Path()
            for j in values.indices {
                let p = point(data.positions[j],values[j])
                if j == 0 { path.move(to:p) } else { path.addLine(to:p) }
            }
            return path
        }
        var fill = plot(data.high)
        for j in data.positions.indices.reversed() { fill.addLine(to:point(data.positions[j],data.low[j])) }
        fill.closeSubpath()
        ctx.fill(fill,with:.color(ink.accent.opacity(ink.dark ? 0.24 : 0.13)))
        for j in data.curves.indices where j != selected {
            ctx.stroke(plot(data.curves[j]),with:.color(ink.muted.opacity(0.75)),style:StrokeStyle(lineWidth:1.3,dash:[5,3]))
        }
        ctx.stroke(plot(data.curves[selected]),with:.color(ink.accent),lineWidth:2.3)
        let p = point(probe,value)
        var line = Path()
        line.move(to:CGPoint(x:p.x,y:5))
        line.addLine(to:CGPoint(x:p.x,y:bottom))
        ctx.stroke(line,with:.color(ink.accent.opacity(0.7)),style:StrokeStyle(lineWidth:1,dash:[3,3]))
        let dot = Path(ellipseIn:CGRect(x:p.x-4.5,y:p.y-4.5,width:9,height:9))
        ctx.fill(dot,with:.color(ink.panel))
        ctx.stroke(dot,with:.color(ink.accent),lineWidth:2.5)
    }
}
