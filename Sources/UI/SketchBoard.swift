import SwiftUI

struct SketchBoard: View {
    @Binding var draft: SketchDraft
    @Environment(\.colorScheme) private var scheme
    @State private var down: V2?

    var body: some View {
        let i = Ink(scheme)
        GeometryReader { geo in
            let size = geo.size.vector
            ZStack {
                Canvas { ctx,s in draw(&ctx,size:s.vector,ink:i) }
                    .background(i.base)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance:0)
                        .onChanged { gesture in
                            let from = V2(gesture.startLocation.x,gesture.startLocation.y)
                            let now = V2(gesture.location.x,gesture.location.y)
                            down = draft.point(from,size:size)
                            draft.cursor = draft.point(now,size:size)
                        }.onEnded { gesture in
                            down = nil
                            draft.finishStroke(from:V2(gesture.startLocation.x,gesture.startLocation.y),
                                               to:V2(gesture.location.x,gesture.location.y), size:size)
                        })
                    .accessibilityElement().accessibilityLabel("XY sketch canvas").accessibilityAddTraits(.isImage)
                    .accessibilityValue("\(draft.sketch.entities.count) elements. " + (draft.info ?? (draft.validLoop == nil ? "Empty" : "Closed")))
                    .accessibilityHint("Use Insert at centre or Append segment and the dimension controls to draw without dragging.")
                VStack {
                    HStack {
                        Text("XY   ·   \(millimetres(draft.spacing)) grid").fontUI(11,.medium,mono:true)
                            .padding(8).modifier(FloatingBar())
                        Spacer()
                        Tool("Snap","dot.scope",active:draft.snap,words:true) { draft.snap.toggle() }
                            .modifier(FloatingBar())
                    }
                    Spacer()
                    HStack(spacing:2) {
                        Tool("Zoom out","minus.magnifyingglass") { draft.zoom = max(0.006,draft.zoom/1.4) }
                        Tool("Fit sketch","viewfinder") { draft.fit() }
                        Tool("Zoom in","plus.magnifyingglass") { draft.zoom = min(200,draft.zoom*1.4) }
                    }.padding(3).modifier(FloatingBar())
                }.padding(12)
            }
        }
    }

    private func draw(_ ctx: inout GraphicsContext, size: V2, ink: Ink) {
        let origin = draft.screen(.zero,size:size)
        let spacing = draft.spacing * draft.scale(size)
        var grid = Path()
        if spacing >= 5 {
            for x in stride(from:origin.x.truncatingRemainder(dividingBy:spacing),through:size.x,by:spacing) {
                grid.move(to:CGPoint(x:x,y:0)); grid.addLine(to:CGPoint(x:x,y:size.y))
            }
            for y in stride(from:origin.y.truncatingRemainder(dividingBy:spacing),through:size.y,by:spacing) {
                grid.move(to:CGPoint(x:0,y:y)); grid.addLine(to:CGPoint(x:size.x,y:y))
            }
        }
        ctx.stroke(grid,with:.color(ink.edge.opacity(0.65)),lineWidth:0.8)
        var x = Path(), y = Path()
        x.move(to:CGPoint(x:0,y:origin.y)); x.addLine(to:CGPoint(x:size.x,y:origin.y))
        y.move(to:CGPoint(x:origin.x,y:0)); y.addLine(to:CGPoint(x:origin.x,y:size.y))
        ctx.stroke(x,with:.color(ink.red.opacity(0.57)),lineWidth:1)
        ctx.stroke(y,with:.color(ink.green.opacity(0.57)),lineWidth:1)
        func path(_ p: [V2], closed: Bool) -> Path {
            var line = Path()
            line.addLines(p.map { draft.screen($0,size:size).cg })
            if closed { line.closeSubpath() }
            return line
        }
        if let loop = draft.validLoop { ctx.fill(path(loop,closed:true),with:.color(ink.accent.opacity(0.15))) }
        for (index,e) in draft.solved.enumerated() {
            let c = index == draft.selected ? ink.orange : ink.accent
            ctx.stroke(path(e.points,closed:e.kind.closed),with:.color(c),lineWidth:index == draft.selected ? 3 : 2)
            for vertex in [e.start,e.end] {
                let p = draft.screen(vertex,size:size)
                ctx.fill(Path(ellipseIn:CGRect(x:p.x-3,y:p.y-3,width:6,height:6)),with:.color(c))
            }
            if !e.kind.closed {
                let a = draft.screen(e.start,size:size), b = draft.screen(e.end,size:size)
                let normal = V2(b.y - a.y,a.x - b.x) / max((b-a).norm,0.001)
                let label = Text("\(index+1) · " + millimetres(e.length)).font(.system(size:11,weight:.semibold,design:.monospaced)).foregroundColor(c)
                ctx.draw(label,at:((a+b)/2 + normal*15).cg)
            }
        }
        for (n,point) in draft.sketch.points.enumerated() {
            let p = draft.screen(point,size:size)
            ctx.stroke(Path(ellipseIn:CGRect(x:p.x-4,y:p.y-4,width:8,height:8)),with:.color(ink.green),lineWidth:2)
            ctx.draw(Text("P"+String(n+1)).font(.system(size:11,weight:.medium)).foregroundColor(ink.green),at:(p+V2(12,-9)).cg)
        }
        if !draft.placingPoints, let start = draft.nextStart ?? down {
            let p = draft.screen(start,size:size)
            ctx.stroke(Path(ellipseIn:CGRect(x:p.x-6,y:p.y-6,width:12,height:12)),with:.color(ink.green),lineWidth:1.8)
            if let end = draft.cursor, (start-end).norm > 1e-5 {
                let edge = SketchEntity(kind:draft.tool,start:start,end:end,rise:max(0.001,(end-start).norm*0.3))
                ctx.stroke(path(edge.points,closed:edge.kind.closed),with:.color(ink.accent),style:StrokeStyle(lineWidth:2,dash:[5,3]))
            }
        }
    }
}
