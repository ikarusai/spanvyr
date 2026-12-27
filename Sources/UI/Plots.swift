import SwiftUI

struct PlotPoint: Identifiable {
    var id: Int
    var point: V2
    var highlighted = false
}

struct TracePlot: View {
    @Environment(\.colorScheme) private var scheme
    let points: [V2]
    let xUnit: String
    let yUnit: String
    let title: String
    let tint: Color
    var discrete = false
    var bounds: [Double]?
    var probeValue: Double?
    @Binding var fraction: Double

    private var current: Int { Int((Double(max(0,points.count-1)) * fraction).rounded()).clamped(0,max(0,points.count-1)) }
    private var selected: V2 {
        guard let first = points.first, let last = points.last else { return .zero }
        if discrete { return points[current] }
        let x = first.x + fraction*(last.x-first.x)
        var value = probeValue
        if value == nil, let index = points.lastIndex(where: { $0.x <= x }) {
            let p = points[index], next = points[min(index+1,points.count-1)]
            value = (next.x==p.x ? p.y : p.y+(next.y-p.y)*(x-p.x)/(next.x-p.x))
        }
        return V2(x,value ?? first.y)
    }

    var body: some View {
        let i = Ink(scheme)
        let mark = selected
        GeometryReader { geo in
            Canvas { ctx,size in
                guard let head = points.first, let tail = points.last, size.width > 100 && size.height>48 else { return }
                let x0 = head.x, x1 = tail.x
                let limits = bounds?.count == points.count ? bounds : nil
                let lows = points.indices.map { points[$0].y - (limits?[$0] ?? 0) }
                let highs = points.indices.map { points[$0].y + (limits?[$0] ?? 0) }
                let y0 = min(lows.min() ?? 0,0), y1 = max(highs.max() ?? 0,0)
                let lo = y0 == y1 ? -1.0 : y0, hi = y0 == y1 ? 1.0 : y1
                let left = 65.0, right = size.width-14, top = 11.0, bottom = size.height-24
                let width = right-left, height = bottom-top
                let pad = discrete ? min(18, width/Double(max(1,points.count))/2) : 0
                func xy(_ p: V2) -> CGPoint {
                    let x = x1>x0 ? left+pad+(p.x-x0)/(x1-x0)*(width-2*pad) : (left+right)/2
                    return CGPoint(x:x,y:bottom - (p.y-lo)/(hi-lo)*height)
                }
                func line(_ a: CGPoint, _ b: CGPoint, _ c: Color, dash: [CGFloat] = []) {
                    var path = Path()
                    path.move(to:a); path.addLine(to:b)
                    ctx.stroke(path,with:.color(c),style:StrokeStyle(lineWidth:1,dash:dash))
                }
                func label(_ s: String, _ p: CGPoint, _ anchor: UnitPoint) {
                    ctx.draw(Text(s).font(.system(size:10.5,weight:.medium,design:.monospaced)).foregroundColor(i.muted),at:p,anchor:anchor)
                }
                let base = xy(.zero).y
                for j in 0...4 {
                    let part = Double(j)/4
                    let x = left + part*width
                    let y = top + part*height
                    line(CGPoint(x:left,y:y), CGPoint(x:right,y:y), i.edge.opacity(0.8))
                    line(CGPoint(x:x,y:top), CGPoint(x:x,y:bottom), i.edge.opacity(0.62))
                    if j == 0 || j == 4 || j == 2 && height>75 {
                        label(magnitude(hi - part*(hi-lo)),CGPoint(x:left-9,y:y),.trailing)
                    }
                    if !discrete && (width > 410 || j%2==0) {
                        let text = number(x0+(x1-x0)*part,places:2) + (j == 4 ? " "+xUnit : "")
                        label(text,CGPoint(x:x,y:bottom+14),j==4 ? .trailing : j==0 ? .leading : .center)
                    }
                }
                line(CGPoint(x:left,y:base),CGPoint(x:right,y:base),i.quiet.opacity(0.7))
                if discrete {
                    let w = max(2.0,min(28,width/Double(points.count)*0.63))
                    for (k,d) in points.enumerated() {
                        let pos = xy(d)
                        let rect = CGRect(x:pos.x-w/2,y:min(pos.y,base),width:w,height:max(1,abs(pos.y-base)))
                        let positive = d.y>=0
                        let c = positive ? i.orange : i.accent
                        ctx.fill(Path(roundedRect:rect,cornerRadius:2),with:.color(c.opacity(k==current ? 1 : 0.72)))
                        if let limits, limits[k] > 0 {
                            let p = xy(V2(d.x,lows[k])), q = xy(V2(d.x,highs[k]))
                            let side = min(5,w/2)
                            line(p,q,i.label)
                            for e in [p,q] { line(CGPoint(x:e.x-side,y:e.y),CGPoint(x:e.x+side,y:e.y),i.label) }
                        }
                        let stride = max(1,Int(ceil(38*Double(points.count)/width)))
                        if k == current || (k%stride==0 && abs(k-current)>=stride) {
                            label(number(d.x,places:0),CGPoint(x:pos.x,y:bottom+14),.center)
                        }
                    }
                } else {
                    var curve = Path()
                    curve.addLines(points.map(xy))
                    var fill = curve
                    fill.addLine(to:CGPoint(x:right,y:base))
                    fill.addLine(to:CGPoint(x:left,y:base))
                    fill.closeSubpath()
                    ctx.fill(fill,with:.linearGradient(Gradient(colors:[tint.opacity(0.19),tint.opacity(0.035)]),
                                                       startPoint:CGPoint(x:0,y:top),endPoint:CGPoint(x:0,y:bottom)))
                    ctx.stroke(curve,with:.color(tint),style:StrokeStyle(lineWidth:2.25,lineJoin:.round))
                }
                let p = xy(mark)
                line(CGPoint(x:p.x,y:top),CGPoint(x:p.x,y:bottom),i.muted,dash:[3,3])
                let dot = Path(ellipseIn:CGRect(x:p.x-4.5,y:p.y-4.5,width:9,height:9))
                ctx.fill(dot,with:.color(tint))
                ctx.stroke(dot,with:.color(i.panel),lineWidth:1.8)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:0).onChanged { gesture in
                let width = max(1,geo.size.width-79)
                let pad = discrete ? min(18,width/Double(max(1,points.count))/2) : 0
                let f = ((gesture.location.x - 65-pad)/max(1,width-2*pad)).clamped(0,1)
                fraction = f
            })
            .accessibilityElement()
            .accessibilityLabel(title).accessibilityAddTraits(.isImage)
            .accessibilityValue("\(number(mark.x)) \(xUnit), \(magnitude(mark.y,places:4)) \(yUnit)")
            .accessibilityHint("Adjust the probe to inspect another sample.")
            .accessibilityAdjustableAction { direction in
                let step = discrete ? 1/Double(max(1,points.count-1)) : 0.01
                fraction = (fraction + step*(direction == .increment ? 1 : -1)).clamped(0,1)
            }
        }
    }
}

struct StudyShelf: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let i = Ink(scheme)
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                Menu {
                    ForEach(store.study.fields) { f in
                        Button(f.rawValue + " · " + f.unit) { store.field = f }
                    }
                } label: { Label(store.field.rawValue,systemImage:"chart.xyaxis.line") }
                .lowKeyMenu().accessibilityLabel("Diagram").accessibilityValue(store.field.rawValue)
                if case .beam = store.study {
                    ViewThatFits { Text(store.field.beamMeaning).fontUI(11.5).foregroundStyle(i.muted).fixedSize(); EmptyView() }
                }
                Spacer(minLength:0)
                Tool("Previous sample","chevron.left") { adjust(-1) }
                Tool("Next sample","chevron.right") { adjust(1) }
                Tool("Hide diagram","chevron.down") { store.showShelf = false }
            }.padding(.horizontal,13).frame(height:38)
            Rule()
            GeometryReader { geo in
                HStack(spacing: 10) {
                    chart.frame(maxWidth:.infinity,maxHeight:.infinity)
                    Rule(vertical:true)
                    VStack(alignment:.leading,spacing:8) {
                        readout
                    }.padding(.horizontal,9).frame(width:geo.size.width > 610 ? 165 : 139,alignment:.leading)
                }.padding(.vertical,9).padding(.trailing,7)
            }
        }.background(i.panel)
    }

    private var count: Int {
        if case .truss(let r) = store.study { return store.field == .displacement ? r.displacements.count : r.members.count }
        return 0
    }

    private var index: Int {
        get { store.field == .displacement ? store.jointIndex : store.memberIndex }
        nonmutating set {
            if store.field == .displacement { store.jointIndex = newValue }
            else { store.memberIndex = newValue }
        }
    }

    private func adjust(_ direction: Int) {
        if count>0 { index = (index+direction).clamped(0,count-1) }
        else { store.probe = (store.probe+Double(direction)*0.01).clamped(0,1) }
    }

    @ViewBuilder private var chart: some View {
        @Bindable var store = store
        let i = Ink(scheme)
        switch store.study {
        case .beam(let b):
            let points = b.samples(140,jumps:store.field == .shear).map { station in
                V2(station.x*1000, store.field.beamValue(station))
            }
            TracePlot(points:points,xUnit:"mm",yUnit:store.field.unit,title:store.field.rawValue + " along beam",tint:i.accent,
                      probeValue:store.field.beamValue(b.at(store.probe*b.span)),fraction:$store.probe)
        case .truss(let t):
            let values = (0..<count).map { V2(Double($0+1),store.field.memberValue(t,$0)) }
            let n = max(1,count-1)
            let f = Binding(get: { Double(index)/Double(n) },set:{ v in index = Int((v*Double(n)).rounded()).clamped(0,n) })
            TracePlot(points:values,xUnit:store.field == .displacement ? "node" : "member",yUnit:store.field.unit,
                      title:store.field.rawValue,tint:i.accent,discrete:true,fraction:f)
        case .none(let problem): Hint(problem,warning:true).padding(.horizontal,15)
        }
    }

    @ViewBuilder private var readout: some View {
        let i = Ink(scheme)
        switch store.study {
        case .beam(let b):
            let point = b.at(store.probe*b.span)
            let value = store.field.beamValue(point)
            PanelTitle("Probe")
            Text("x = " + millimetres(point.x,places:3)).fontUI(12,.medium,mono:true)
            Text(magnitude(value,places:4) + " " + store.field.unit).fontUI(16,.semibold).monospacedDigit()
                .foregroundStyle(i.accent).lineLimit(1).minimumScaleFactor(0.67)
            StudioSlider(label:"Probe position",value:store.probe,detail:millimetres(point.x)) { store.probe = $0 }
        case .truss(let t):
            let value = store.field.memberValue(t,index.clamped(0,max(0,count-1)))
            PanelTitle(store.field == .displacement ? "Joint \(index+1)" : "Bar \(index+1)")
            Text(magnitude(value,places:4) + " " + store.field.unit).fontUI(15,.semibold).monospacedDigit()
                .foregroundStyle(i.accent).lineLimit(1).minimumScaleFactor(0.67)
            Hint(store.field == .displacement ? "Nodal magnitude" : value>1e-8 ? "Tension" : value < -1e-8 ? "Compression" : "Zero")
        case .none: EmptyView()
        }
    }
}
