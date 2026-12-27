import SwiftUI
import simd

struct StudyOverlay: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { systemReduceMotion || store.reduceMotion }
    var body: some View {
        let i = Ink(scheme)
        GeometryReader { geo in
            let size = geo.size.vector
            let compact = size.x < 760
            ZStack {
                Canvas { ctx, actual in
                    let lens = store.camera.lens(actual.vector)
                    draw(&ctx,lens:lens,ink:i)
                }.accessibilityHidden(true)
                VStack {
                    if store.study.problem == nil {
                        if !compact {
                            HStack(spacing:6) {
                                Image(systemName:"scope")
                                Text("Motion " + scaleText + "×")
                                if store.playing { Text("· static field") }
                            }
                            .fontUI(11.5,.semibold).monospacedDigit().foregroundStyle(i.label)
                            .padding(.horizontal,10).frame(height:30).modifier(FloatingBar())
                        }
                        Spacer()
                        Legend(compact:compact)
                            .padding(.bottom,compact ? 48 : 0)
                    }
                }.padding(compact ? 10 : 15)
            }
        }
        .allowsHitTesting(false)
        .task(id:store.playing && !reduceMotion) {
            guard store.playing && !reduceMotion else { return }
            let start = ContinuousClock.now
            while !Task.isCancelled && store.playing {
                let d = start.duration(to:.now).components
                let t = Double(d.seconds) + Double(d.attoseconds)/1e18
                store.animateFrame(0.5+0.5*cos(t*2.2))
                do { try await Task.sleep(for:.milliseconds(33)) } catch { break }
            }
        }
        .onChange(of: reduceMotion, initial:true) { _,on in
            if on { store.playing = false; store.animateFrame(1) }
        }
    }

    var scaleText: String { magnitude(store.gain,places:2) }

    private func draw(_ ctx: inout GraphicsContext, lens: Lens, ink: Ink) {
        let compact = lens.size.x < 580
        let loadColor = ink.orange
        let supportColor = ink.dark ? Color(hex:0xB3C6DF) : Color(hex:0x405778)
        func path(_ pts: [V2],_ color: Color,_ width: Double = 1.5,dashed: Bool = false) {
            var line = Path()
            line.addLines(pts.map(\.cg))
            ctx.stroke(line,with:.color(color),style:StrokeStyle(lineWidth:width,lineCap:.round,lineJoin:.round,dash:dashed ? [5,4] : []))
        }
        func text(_ s: String,_ p: V2,_ c: Color, boxed: Bool = true) {
            let value = ctx.resolve(Text(s).font(.system(size:compact ? 10 : 11.5,weight:.semibold,design:.monospaced)).foregroundColor(c))
            let w = value.measure(in:lens.size.cgSize).width+12
            let safe = V2(p.x.clamped(w/2+4,lens.size.x-w/2-4),p.y.clamped(14,lens.size.y-14))
            if boxed {
                let rect = CGRect(x:safe.x-w/2,y:safe.y-10,width:w,height:20)
                ctx.fill(Path(roundedRect:rect,cornerRadius:5),with:.color(ink.panel.opacity(0.95)))
            }
            ctx.draw(value,at:safe.cg)
        }
        func drawLoadLine(_ a: V2, _ b: V2, _ color: Color) {
            path([a,b],color,2.2)
            let d = (b-a)/max(0.001,(b-a).norm)
            let n = V2(d.y,-d.x)
            path([b-d*7-n*4,b,b-d*7+n*4],color,2.1)
        }
        func joint(_ p: V2,_ color: Color, radius: Double = 3.8) {
            let circle = Path(ellipseIn:CGRect(x:p.x-radius,y:p.y-radius,width:radius*2,height:radius*2))
            ctx.fill(circle,with:.color(ink.panel))
            ctx.stroke(circle,with:.color(color),lineWidth:1.7)
        }
        @discardableResult
        func arrow(at point:V3, direction:V3, label:String?, length:Double) -> V2? {
            let p = lens.project(point)
            let projection = lens.loadDirection(direction,at:point)
            switch projection {
            case .absent: return nil
            case .arrow(let d):
                let end = p-d*5, start = end-d*length
                drawLoadLine(start,end,loadColor)
                if let label { text(label,start-d*15,loadColor) }
                return start
            case .intoScreen,.outOfScreen:
                let centre = p + V2(0,length < 30 ? -12 : -32)
                joint(centre,loadColor,radius:6)
                if projection == .intoScreen {
                    for slope in [-1.0,1] {
                        let u = V2(3,3*slope)
                        path([centre-u,centre+u],loadColor)
                    }
                } else {
                    ctx.fill(Path(ellipseIn:CGRect(x:centre.x-2,y:centre.y-2,width:4,height:4)),with:.color(loadColor))
                }
                if let label { text(label,centre-V2(0,20),loadColor) }
                return nil
            }
        }
        func support(_ p: V2,_ style: NodeSupport) {
            if style == .free { return }
            let down = style == .rollerX ? V2(1,0) : V2(0,1)
            let r = V2(down.y,-down.x)
            let base = p+down*14
            path([p,base-r*9,base+r*9,p],supportColor,1.6)
            if style == .rollerY || style == .rollerX {
                for sign in [-1.0,1.0] { joint(base+down*3+r*(sign*5),supportColor,radius:2.4) }
            }
            let bottom = base+down*(style == .pin ? 2 : 7)
            path([bottom-r*13,bottom+r*13],supportColor,1.6)
        }
        switch store.study {
        case .beam(let b):
            func position(_ x: Double,_ y: Double = 0) -> V3 {
                b.at(x).position(span:b.span,factor:store.gain,y:y)
            }
            let d = b.input.size
            let a = lens.project(position(0)), end = lens.project(position(b.span))
            path([a,lens.project(V3(b.span/2,0,0))],ink.muted.opacity(0.8),1.2,dashed:true)
            if store.showLoads {
                if b.load.support == .cantilever {
                    let top = lens.project(position(0,d.height*0.9)), bottom = lens.project(position(0,-d.height*0.9))
                    path([top,bottom],supportColor,2.5)
                    for j in 0...6 {
                        let p = top+(bottom-top)*(Double(j)/6)
                        path([p,p+V2(-9,6)],supportColor,1.4)
                    }
                } else {
                    support(lens.project(position(0,-d.height/2)),.pin)
                    support(lens.project(position(b.span,-d.height/2)),.rollerY)
                }
                if b.load.distributed != 0 {
                    let s = b.load.distributed > 0 ? 1.0 : -1.0
                    var trace = [V2]()
                    let tag = b.load.force != 0 && b.load.fraction < 0.5 ? 6 : 2
                    for j in 0...8 {
                        let x = Double(j)*b.span/8
                        let p = position(x,s*d.height/2)
                        let label = j == tag ? magnitude(abs(b.load.distributed))+" N/m" : nil
                        if let start = arrow(at:p,direction:V3(0,-s,0),label:label,length:26) {
                            trace.append(start)
                        }
                    }
                    if trace.count>1 { path(trace,loadColor,1.4) }
                }
                if b.load.force != 0 {
                    let s = b.load.force>0 ? 1.0 : -1.0
                    arrow(at:position(b.a,s*d.height/2),direction:V3(0,-s,0),
                          label:magnitude(abs(b.load.force))+" N",length:compact ? 44 : 64)
                }
                if b.load.couple != 0 {
                    let sign = b.load.couple>0 ? 1.0 : -1.0
                    let right = lens.projectedDirection(Axis.x.unit,at:position(b.span))
                    let down = lens.projectedDirection(-Axis.y.unit,at:position(b.span))
                    if abs(right.cross(down)) > 0.15 {
                        var arc = [V2]()
                        let radius = 23.0 / max(right.norm,down.norm)
                        for j in 0...28 {
                            let t = (-0.52+Double(j)/28)*Double.pi*sign
                            arc.append(end + (right*cos(t)+down*sin(t))*radius)
                        }
                        path(arc,loadColor,2.2)
                        drawLoadLine(arc[24],arc[28],loadColor)
                    }
                    let below = b.load.support == .simple ? lens.project(position(b.span,-d.height/2)).y + 43 : end.y+43
                    let caption = V2(end.x+(right.x < 0 ? -24 : 24),max(end.y+43,below))
                    text(displaySigned(b.load.couple)+" N·m",caption,loadColor)
                }
            }
            let station = b.span * store.probe
            let marker = lens.project(position(station))
            let top = lens.project(position(station,d.height*0.76))
            let lower = lens.project(position(station,-d.height*0.76))
            path([top,lower],ink.label,1.2,dashed:true)
            joint(marker,ink.label,radius:4)
        case .truss, .none:
            guard let graph = store.selected?.truss else { return }
            let spatial = store.trussPoints.map { V3($0,0) }
            let points = spatial.map(lens.project)
            let isolated = Set(graph.isolatedNodes)
            for (index,bar) in graph.bars.enumerated() {
                if store.study.problem == nil {
                    let a = lens.project(V3(graph.nodes[bar.a].point,0)), b = lens.project(V3(graph.nodes[bar.b].point,0))
                    path([a,b],ink.muted.opacity(0.55),1,dashed:true)
                }
                if index == store.memberIndex && store.field != .displacement {
                    let p = (points[bar.a]+points[bar.b])/2
                    text("B\(index+1)",p+V2(0,19),ink.label)
                }
            }
            for (j,node) in graph.nodes.enumerated() {
                let p = points[j]
                if store.showLoads {
                    support(p+V2(0,5),node.support)
                    if node.load.norm>0 {
                        arrow(at:spatial[j],direction:V3(node.load,0),label:magnitude(node.load.norm)+" N",length:compact ? 34 : 53)
                    }
                }
                let active = j == store.jointIndex
                joint(p,active || isolated.contains(j) ? ink.orange : ink.label,radius:active ? 5.5 : 3.2)
                if isolated.contains(j) {
                    let cross = V2(3.0,3.0)
                    path([p-cross,p+cross],ink.orange)
                    let second = V2(3.0,-3.0)
                    path([p-second,p+second],ink.orange)
                }
                if active {
                    let label = "J\(j+1)" + (isolated.contains(j) ? " · unconnected" : "")
                    text(label,p+V2(0,25),ink.orange)
                }
            }
        }
    }
}

extension V2 {
    var cgSize: CGSize { CGSize(width:x,height:y) }
}

struct Legend: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let compact: Bool
    var body: some View {
        let field = store.field, peak = store.study.peak(field)
        let positive = store.selected?.kind == .truss && field == .displacement
        let colors = (positive ? [0.0,0.5,1] : [-1,-0.5,0,0.5,1]).map { Color(rgb:fieldColor($0)) }
        let i = Ink(scheme)
        VStack(alignment:.leading,spacing:5) {
            HStack(spacing:6) {
                Text(field.rawValue + " · " + field.unit).fontUI(11.5,.semibold)
                if compact { Text("Motion " + magnitude(store.gain,places:1)+"×").fontUI(11,.medium).foregroundStyle(i.muted) }
                if positive { Text("Bar avg.").fontUI(10.5).foregroundStyle(i.muted) }
            }
            HStack(spacing:7) {
                Text(peak>0 && !positive ? "−"+magnitude(peak) : "0")
                LinearGradient(colors:peak>0 ? colors : [Color(rgb:fieldColor(0))], startPoint:.leading,endPoint:.trailing)
                    .frame(width:compact ? 75 : 115,height:7).clipShape(Capsule())
                Text(magnitude(peak))
            }.fontUI(11,.medium,mono:true)
        }
        .padding(.horizontal,10).padding(.vertical,7).modifier(FloatingBar())
        .accessibilityElement(children:.combine)
        .accessibilityLabel("\(field.rawValue) in \(field.unit). Lower end \(positive ? 0 : -peak), upper end \(peak). Drawn displacement \(store.gain) times.")
    }
}
