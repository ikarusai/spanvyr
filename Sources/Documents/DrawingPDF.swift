import Foundation
import CoreGraphics

enum DrawingPDF {
    static func make(_ snapshot:OutputSnapshot, geometry:DrawingGeometry) throws -> Data {
        let p = try Paper(widthMM:420,heightMM:297,title:snapshot.subject+" - orthographic drawing")
        let bodies = try snapshot.bodies
        let margin = 34.0, width = p.width-2*margin, row = 319.0
        let a = floor(width*0.64), b = width-a, x = margin+a, y = 95.0
        let scale = fittingScale(span:geometry.bounds.span,left:a-150,right:b-150,vertical:row-108)
        let annotation = snapshot.project.note.trimmingCharacters(in:.whitespacesAndNewlines)
        let details = bodies.count == 1 ? features(bodies[0].part) : []
        let note = ([annotation.isEmpty ? "No project annotation." : annotation]+details).joined(separator:"\n")
        let wrapped = p.wrap(note,width:b-44,size:12)
        p.page()
        header(p,snapshot.subject,"ORTHOGRAPHIC  /  01")
        p.outline(margin,y,width,2*row)
        p.line(x,y,x,y+2*row)
        p.line(margin,y+row,margin+width,y+row)
        for view in geometry.views {
            let px = view.view == .right ? x : margin
            let py = view.view == .top ? y : y+row
            let w = view.view == .right ? b : a
            draw(view,on:p,frame:CGRect(x:px,y:py,width:w,height:row),ratio:scale)
        }
        let start = x+21
        p.box(x+1,y+1,b-2,38,.shade)
        p.text("DESIGN DATA",start,y+25,11,.heavy,.minor)
        p.text(snapshot.scope == .assembly ? "World coordinates" : "Component coordinates",x+b-20,y+25,11,.medium,.blue,align:.right)
        let mass = bodies.reduce(0.0) { $0+$1.mass }
        let materialNames = Set(bodies.map { $0.part.material.name })
        let material = materialNames.count == 1 ? (materialNames.first ?? "") : "\(materialNames.count) material names"
        let label = bodies.count == 1 ? (bodies.first?.part.kind.title ?? "Component") : "\(bodies.count) instances"
        let span = geometry.bounds.span
        let dimensions = [span.x,span.y,span.z].map { dimension($0) }.joined(separator:" × ")+" mm"
        let info = [("Scope",label),("Material",material),("Mass",massLabel(mass)),("X × Y × Z",dimensions)]
        for (j,pair) in info.enumerated() {
            let baseline = y+63+Double(j)*22
            p.text(pair.0,start,baseline,12,.regular,.minor)
            p.text(pair.1,x+b-21,baseline,12,.medium,.body,limit:b-128,align:.right)
        }
        p.line(start,y+146,x+b-21,y+146,.faint)
        p.text("PROJECT ANNOTATION",start,y+168,10.5,.heavy,.blue)
        for (j,line) in wrapped.prefix(6).enumerated() {
            p.text(line,start,y+190+17*Double(j),12,.regular,.body,limit:b-42)
        }
        if wrapped.count>6 { p.text("Full annotation on following sheets",start,y+299,11,.medium,.blue) }
        let footer = y+2*row+24
        let ratio = scale>=1 ? number(scale)+":1" : "1:"+number(1/scale,places:5)
        p.text("A3   /   THIRD-ANGLE PROJECTION    •    SCALE "+ratio+" AT 100%    •    DIMENSIONS IN mm",margin,footer,11,.heavy,.body)
        p.text("SHEET 01",p.width-margin,footer,11,.heavy,.blue,align:.right)
        p.text("Dimensions follow undeformed mesh extents. Curves are faceted. Verify exact geometry and tolerances before fabrication.",margin,footer+23,11.5,.regular,.minor)
        p.text("Concept drawing   /   SPANVYR 0.5",p.width-margin,footer+23,11,.medium,.minor,align:.right)
        if wrapped.count > 6 {
            let lines = p.wrap(note,width:width-42,size:13)
            for start in stride(from:0,to:lines.count,by:32) {
                try Task.checkCancellation()
                p.page()
                header(p,snapshot.subject,"ANNOTATION  /  "+String(p.count))
                p.text("PROJECT ANNOTATION",margin,127,13,.heavy,.blue)
                for (j,line) in lines[start..<min(start+32,lines.count)].enumerated() {
                    p.text(line,margin,157+Double(j)*19,13,.regular,.body,limit:width)
                }
                p.line(margin,775,p.width-margin,775)
                p.text("SPANVYR 0.5  /  Concept drawing",margin,796,11,.medium,.minor)
                p.text("SHEET "+String(p.count),p.width-margin,796,11,.heavy,.blue,align:.right)
            }
        }
        return try p.close()
    }

    private static func features(_ part:Part) -> [String] {
        let holes = part.activeFeatures.filter { $0.kind == .hole }
        var rows = [String]()
        if !holes.isEmpty {
            rows.append("Hole inputs from feature history, local centres in mm")
            var done = Set<UUID>()
            for op in holes where !done.contains(op.id) {
                let group = holes.filter { $0.axis == op.axis && $0.amount == op.amount }
                let axes = Axis.allCases.filter { $0 != op.axis }.map(\.rawValue).joined(separator:",")
                let pairs = group.map { "("+dimension($0.offset.x)+", "+dimension($0.offset.y)+")" }
                let size = String(group.count)+" × D "+dimension(op.amount*2)
                rows.append(size+" along "+op.axis.rawValue+"  /  "+axes+"  "+pairs.joined(separator:"  "))
                done.formUnion(group.map(\.id))
            }
        }
        if part.kind == .beam {
            let profile = part.size.profile
            rows.append("Base section  /  "+profile.description)
            if profile != .solid { rows.append("Wall  /  "+millimetres(part.size.wall,places:4)) }
        }
        return rows
    }

    private static func header(_ p:Paper,_ subject:String,_ caption:String) {
        p.wordmark(34,39)
        p.text(subject,34,76,24,.heavy,.body,limit:p.width-400)
        p.text("ENGINEERING DRAWING",p.width-34,39,11,.heavy,.blue,align:.right)
        p.text(caption,p.width-34,75,12,.medium,.minor,align:.right)
    }

    /// All views have a common physical scale. Choose a legible ratio below every panel's bound.
    static func fittingScale(span:V3,left:Double,right:Double,vertical:Double) -> Double {
        let factor = Paper.pointsPerMM*1000
        let maximum = min(left/span.x,right/span.z,vertical/span.y,vertical/span.z)/factor
        guard maximum.isFinite && maximum>0 else { return 1 }
        let base = pow(10,floor(log10(maximum)))
        let steps = [1.0,1.25,1.6,2.0,2.5,3.125,4.0,5.0,6.25,8.0]
        return (steps.last(where:{ $0*base<=maximum }) ?? 1)*base
    }
    private static func dimension(_ metres:Double) -> String {
        let n = metres*1000
        return n > 0 && n < 0.0001 ? magnitude(n) : number(n,places:4)
    }

    private static func draw(_ view:DrawingPlane,on paper:Paper,frame:CGRect,ratio:Double) {
        let factor = ratio*Paper.pointsPerMM*1000
        let half = view.extent*(factor/2)
        let cx = frame.midX-26, cy = frame.midY-6
        let x1 = cx-half.x, x2 = cx+half.x, y1 = cy-half.y, y2 = cy+half.y
        let axes = view.view == .front ? "X / Y" : (view.view == .top ? "X / -Z" : "-Z / Y")
        let c = paper.context
        paper.text(view.view.rawValue.uppercased(),frame.minX+18,frame.minY+25,11,.heavy,.minor)
        paper.text(axes,frame.maxX-18,frame.minY+25,10,.mono,.minor,align:.right)
        for outline in [false,true] {
            c.setStrokeColor((outline ? PrintInk.body : PrintInk.minor).color)
            c.setLineWidth(outline ? 1.02 : 0.66)
            c.beginPath()
            for edge in view.lines where edge.outline == outline {
                c.move(to:paper.xy(cx+factor*edge.a.x,cy-factor*edge.a.y))
                c.addLine(to:paper.xy(cx+factor*edge.b.x,cy-factor*edge.b.y))
            }
            c.strokePath()
        }
        // Extension lines, diagonal ticks and clear dimension text. Keep small values outside narrow outlines.
        let y = y2+26, x = x2+32
        for edge in [x1,x2] {
            paper.line(edge,y2+4,edge,y+6,.border)
            paper.line(edge-3,y+3,edge+3,y-3,.blue,1)
        }
        paper.line(x1-5,y,x2+5,y,.blue)
        paper.text(dimension(view.extent.x),cx,y+17,11.5,.mono,.blue,align:.center)
        for edge in [y1,y2] {
            paper.line(x2+4,edge,x+6,edge,.border)
            paper.line(x-3,edge+3,x+3,edge-3,.blue,1)
        }
        paper.line(x,y1-5,x,y2+5,.blue)
        let vertical = dimension(view.extent.y)
        paper.text(vertical,x+9,cy+4,min(11.5,95/Double(max(1,vertical.count))),.mono,.blue,limit:59)
    }
}
