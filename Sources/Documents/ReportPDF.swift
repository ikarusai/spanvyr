import Foundation
import CoreGraphics

/// Portable page content built from a frozen, undeformed snapshot. Tables paginate independently.
struct ReportPDF {
    private let p:Paper
    private let data:OutputSnapshot
    private let revision:String
    private let margin = 38.0
    private var width:Double { p.width-2*margin }
    private var end:Double { p.width-margin }

    static func make(_ snapshot:OutputSnapshot) throws -> Data {
        let pdf = try Paper(widthMM:210,heightMM:297,title:snapshot.project.title+" - engineering report")
        let revision = try snapshot.project.revision
        let report = ReportPDF(p:pdf,data:snapshot,revision:revision)
        try report.summary()
        let evidence = StudyPages(p:pdf,title:snapshot.project.title,revision:revision)
        if snapshot.project.requirements?.isEmpty == false {
            try evidence.requirements(Verification(snapshot.project,snapshot.scene))
        }
        if let book = snapshot.project.parameters { try evidence.parameters(book) }
        if let part = snapshot.part, !part.scenarios.isEmpty, part.canStudyBeam {
            try evidence.cases(LoadEnvelope(part))
        }
        try report.inventory()
        try report.variants()
        try report.trials()
        try report.notes()
        return try pdf.close()
    }

    private func begin(_ section:String, _ title:String,_ subtitle:String) throws {
        try Task.checkCancellation()
        p.page()
        p.wordmark(margin,45)
        p.text(section.uppercased(),end,45,10.5,.heavy,.blue,limit:255,align:.right)
        p.text(title,margin,82,23,.heavy,.body,limit:width)
        p.text(subtitle,margin,104,11,.regular,.minor,limit:width)
        p.line(margin,119,end,119,.blue,1.3)
        p.reportFooter(revision,margin:margin)
    }

    private func chips(_ items:[(String,String)],_ y:Double) {
        let size = width / Double(items.count)
        p.box(margin,y,width,58,.shade)
        for (j,item) in items.enumerated() {
            let x = margin+Double(j)*size
            if j>0 { p.line(x,y+10,x,y+48,.faint) }
            p.text(item.0,x+12,y+19,10,.medium,.minor,limit:size-16)
            p.text(item.1,x+12,y+42,15,.heavy,.body,limit:size-16)
        }
    }

    private func detail(_ name:String,_ value:String,_ y:Double) {
        p.text(name,margin,y,11,.medium,.minor,limit:135)
        p.text(value,margin+140,y,11,.medium,.body,limit:width-140)
    }
    private func paragraph(_ message:String,_ y:Double,color:PrintInk = .minor,size:Double = 10.5) -> Double {
        var cursor = y
        for line in p.wrap(message,width:width,size:size) {
            p.text(line,margin,cursor,size,.regular,color)
            cursor += size+4
        }
        return cursor
    }

    private func summary() throws {
        let bill = data.inventory
        let multiple = data.part?.scenarios.isEmpty == false && data.part?.canStudyBeam == true
        let subtitle = multiple ? "Assembly properties and primary load case   /   See Load envelope for governing peaks"
                                : "Assembly properties and the selected component’s static response"
        try begin("Engineering report",data.project.title,subtitle)
        chips([("Instances",String(bill.count)),("Mass",massLabel(bill.mass)),("Volume",magnitude(bill.volume*1e6)+" cm³")],137)
        detail("Centre of mass",bill.center.map { positionLabel($0) } ?? "No production components",219)
        p.line(margin,237,end,237,.faint)
        let study = data.study
        p.text(data.part?.name ?? "Assembly overview",margin,265,17,.heavy,.body,limit:width)
        var warnings = [String]()
        var assumptions:String
        switch study {
        case .beam(let b):
            let m = b.input.material
            detail("Model",b.load.support.label+"   /   "+b.input.size.profile.description,289)
            detail("Geometry",beamSize(b.input),310)
            detail("Material",material(m),331)
            detail(multiple ? "Primary loads" : "Applied loads",loads(b),352)
            detail("Reactions",number(b.leftReaction)+" N left   /   "+number(b.rightReaction)+" N right   /   "+number(b.rootMoment)+" N·m fixed",373)
            chips([("Peak displacement",magnitude(b.peakDisplacement*1e3,places:4)+" mm"),
                   ("Peak bending stress",magnitude(b.peakStress/1e6,places:3)+" MPa"),
                   ("Peak strain",magnitude(b.peakStrain*1e6)+" µε")],393)
            beamPlot(b)
            warnings = b.warnings
            assumptions = "Euler-Bernoulli bending. Constant E and I, small motion, linear elastic material. I = "+magnitude(b.section.inertia*1e12)+" mm⁴. Stress limit "+magnitude(m.limit/1e6)+" MPa is an assumed screen. No automatic gravity, shear flexibility, clamp compliance or buckling."
        case .truss(let t):
            detail("Model","Planar axial rods   /   \(t.truss.nodes.count) joints   /   \(t.truss.bars.count) bars",289)
            detail("Section","Circular rods   /   area "+magnitude(t.area*1e6)+" mm² per member",310)
            detail("Material",material(t.material),331)
            let resultant = t.truss.nodes.reduce(V2.zero) { $0+$1.load }
            let reaction = t.reactions.reduce(V2.zero,+)
            detail("Net load · X, Y",number(resultant.x)+", "+number(resultant.y)+" N",352)
            detail("Net reaction · X, Y",number(reaction.x)+", "+number(reaction.y)+" N",373)
            chips([("Peak displacement",magnitude(t.peakDisplacement*1e3,places:4)+" mm"),
                   ("Peak axial stress",magnitude(t.peakStress/1e6,places:3)+" MPa"),
                   ("Member mass",massLabel(t.mass))],393)
            trussPlot(t)
            warnings = t.warnings
            assumptions = "Direct stiffness with two translations per joint. Ideal pins, axial elastic bars and small motion. Assumed stress limit "+magnitude(t.material.limit/1e6)+" MPa. No bending, connection stiffness, self-weight, buckling or out-of-plane analysis."
        case .none(let reason):
            p.text("Static analysis unavailable",margin,300,13,.medium,.amber)
            _ = paragraph(reason,322,color:.amber)
            if let id = data.selected, let body = data.scene.body(id) {
                detail("Component",body.part.kind.title,391)
                detail("Material",material(body.part.material),412)
                detail("Source",body.geometry.properties.source,433)
                detail("Unit mass",massLabel(body.mass),454)
                detail("Unit surface",magnitude(body.geometry.properties.surface*1e4)+" cm²",475)
                detail("Unit volume",magnitude(body.geometry.properties.volume*1e6)+" cm³",496)
            }
            assumptions = "Component quantities use nominal properties. Assembly totals include patterns and hidden production bodies. Intersecting components are counted separately. Active Boolean tools are excluded."
        }
        if study.problem == nil {
            let balance = try EnergyTool().balance(study)
            let status = balance.relative>1e-7 ? "   /   CHECK" : ""
            let details = magnitude(balance.stored,places:6)+" J stored   /   "+magnitude(balance.applied,places:6)+" J load work"+status
            detail("Elastic energy",details,613)
        }
        p.line(margin,629,end,629,.faint)
        p.text("ASSUMPTIONS AND LIMITS",margin,650,10.5,.heavy,.blue)
        var y = paragraph(assumptions,669)
        for issue in warnings {
            y = paragraph(issue,y+2,color:.amber,size:10)
        }
    }

    private func material(_ m:Material) -> String {
        m.name+"   /   "+magnitude(m.modulus/1e9)+" GPa   /   "+number(m.density)+" kg/m³   /   ν "+number(m.poisson)
    }

    private func beamSize(_ b:BeamInput) -> String {
        let d = b.size
        return millimetres(d.length)+" span   /   "+millimetres(d.width)+" wide   /   "+millimetres(d.height)+" deep" +
            (d.profile == .solid ? "" : "   /   "+millimetres(d.wall)+" wall")
    }

    private func loads(_ b:BeamSolution) -> String {
        let l = b.load
        return loadLabel(l.force)+" N at "+millimetres(b.a)+"   /   "+loadLabel(l.distributed)+" N/m   /   "+loadLabel(l.couple)+" N·m clockwise"
    }

    private func beamPlot(_ b:BeamSolution) {
        let points = b.samples(100)
        let minY = min(0,points.map(\.displacement).min() ?? 0)
        let maxY = max(0,points.map(\.displacement).max() ?? 0)
        let low = minY == maxY ? -0.001 : minY
        let high = minY == maxY ? 0.001 : maxY
        let x = margin+64, y = 484.0, w = width-66, h = 79.0
        p.text("DEFLECTION  /  mm DOWN",margin,473,10,.heavy,.blue)
        p.text("POSITION FROM LEFT SUPPORT",end,473,9,.medium,.minor,align:.right)
        for j in 0...4 {
            let f = Double(j)/4
            let pos = x+w*f
            p.line(pos,y,pos,y+h,.faint)
            p.text(number(1000*b.span*f,places:3)+(j==4 ? " mm" : ""),pos,y+h+16,9,.mono,.minor,align:j==4 ? .right : .center)
        }
        for j in 0...2 {
            let f = Double(j)/2
            let tick = (low+f*(high-low))*1e3
            p.text(magnitude(tick,places:3),x-9,y+h*f+3,9,.mono,.minor,align:.right)
            p.line(x,y+h*f,x+w,y+h*f,.faint)
        }
        let baseline = y-low/(high-low)*h
        p.line(x,baseline,x+w,baseline,.minor)
        let c = p.context
        c.setStrokeColor(PrintInk.blue.color)
        c.setLineWidth(1.7)
        for (j,point) in points.enumerated() {
            let pos = p.xy(x+w*point.x/b.span,y+h*(point.displacement-low)/(high-low))
            if j == 0 { c.move(to:pos) } else { c.addLine(to:pos) }
        }
        c.strokePath()
    }

    private func trussPlot(_ t:TrussSolution) {
        p.text("AXIAL FORCE  /  ORIGINAL GEOMETRY",margin,475,10,.heavy,.blue)
        p.text("Tension",end-125,475,10,.medium,.blue)
        p.text("Compression",end,475,10,.medium,.amber,align:.right)
        let nodes = t.truss.nodes.map(\.point)
        let box = Bounds.around(nodes.map { V3($0,0) })
        let factor = min((width-20)/max(box.span.x,1e-8),92/max(box.span.y,1e-8))
        let coords = nodes.map { V2(p.width/2+($0.x-box.center.x)*factor,536-($0.y-box.center.y)*factor) }
        let maxForce = t.members.map { abs($0.force) }.max() ?? 0
        for (j,bar) in t.truss.bars.enumerated() {
            let a = coords[bar.a], b = coords[bar.b], force = t.members[j].force
            let fractional = maxForce>0 ? abs(force)/maxForce : 0.0
            let ink:PrintInk = fractional < 1e-7 ? .border : (force>0 ? .blue : .amber)
            p.line(a.x,a.y,b.x,b.y,ink,0.8+fractional*2.4)
        }
        for point in coords { p.box(point.x-1.6,point.y-1.6,3.2,3.2,.body) }
    }

    private func inventory() throws {
        let bill = data.inventory
        for start in stride(from:0,to:bill.lines.count,by:24) {
            let last = min(start+24,bill.lines.count)
            try begin("Assembly", "Bill of materials",data.project.title+"   /   Sources \(start+1)-\(last) of \(bill.lines.count)")
            p.box(margin,134,width,26,.shade)
            let x = margin+7
            func line(_ cells:[String],_ baseline:Double,_ heading:Bool = false) {
                let weight:PaperFont = heading ? .heavy : .regular
                let color:PrintInk = heading ? .minor : .body
                p.text(cells[0],x,baseline,10,weight,color,limit:28)
                p.text(cells[1],x+32,baseline,10.5,weight,color,limit:147)
                p.text(cells[2],x+186,baseline,10.5,weight,color,limit:111)
                p.text(cells[3],x+333,baseline,10.5,weight,color,align:.right)
                p.text(cells[4],x+414,baseline,10.5,weight,color,limit:77,align:.right)
                p.text(cells[5],end-7,baseline,10.5,heading ? .heavy : .medium,color,limit:81,align:.right)
            }
            line(["No.","Component","Material","Qty","Unit mass","Subtotal"],151,true)
            for k in start..<last {
                let item = bill.lines[k]
                let y = 178+Double(k-start)*23.1
                line([String(k+1),item.part.name,item.part.material.name,String(item.count),massLabel(item.unitMass),massLabel(item.mass)],y)
                p.line(margin,y+7,end,y+7,.faint)
            }
            p.text("Assembly total   /   \(bill.count) instances",margin,736,12,.heavy,.body)
            p.text(massLabel(bill.mass),end-7,736,13,.heavy,.blue,align:.right)
            p.text("Hidden production parts and patterns are included. Boolean cutters are excluded. Overlaps count twice.",margin,757,10,.regular,.minor)
            let annotation = data.project.note
            if last==bill.lines.count && !annotation.isEmpty && p.wrap(annotation,width:width,size:10).count == 1 {
                p.text(annotation,margin,774,10,.regular,.minor,limit:width)
            }
        }
    }

    private func variants() throws {
        let list = data.project.variants
        for start in stride(from:0,to:list.count,by:12) {
            let last = min(list.count,start+12)
            try begin("Design comparison","Saved variants",data.project.title+"   /   Designs \(start+1)-\(last) of \(list.count)")
            for k in start..<last {
                let v = list[k], b = try BeamSolution(v.input)
                let y = 143+Double(k-start)*50.7
                let title = v.name+(v.challenge.map { "   /   "+$0.rawValue } ?? "")
                p.text(title,margin,y,11,.heavy,.body,limit:width*0.48)
                let result = massLabel(b.mass)+"    "+magnitude(b.peakDisplacement*1e3,places:4)+" mm    "+magnitude(b.peakStress/1e6)+" MPa"
                p.text(result,end,y,10.5,.medium,b.warnings.isEmpty ? .blue : .amber,limit:width*0.50,align:.right)
                let info = b.input.size.profile.name+"  /  "+beamSize(b.input)+"  /  "+b.input.material.name
                p.text(info,margin,y+15,10,.regular,.minor,limit:width)
                p.text(b.load.support.label+"  /  "+loads(b)+(b.warnings.isEmpty ? "" : "  /  Check model limits"),margin,y+29,10,.regular,.minor,limit:width)
                p.line(margin,y+37,end,y+37,.faint)
            }
            if last-start <= 4 { sectionChart(Array(list[start..<last]),y:180+51*Double(last-start)) }
            _ = paragraph("Results list mass, peak absolute displacement and peak bending stress. Compare matching spans and loads. Amber results need a model-limit review.",747)
        }
    }

    private func trials() throws {
        let list = data.project.readings
        for start in stride(from:0,to:list.count,by:9) {
            let last = min(list.count,start+9)
            try begin("Experimental notebook","Recorded trials",data.project.title+"   /   Entries \(start+1)-\(last) of \(list.count)   /   All lengths in mm")
            for k in start..<last {
                let trial = list[k], result = try trial.result()
                let d = result.difference
                let y = 145+Double(k-start)*65
                let manual = trial.source == .manual
                p.text(manual ? "MANUAL" : "SIMULATED",margin,y,10,.heavy,manual ? .teal : .amber)
                p.text("\(k+1)   "+trial.name+"   /   "+trial.specimen,margin+80,y,11,.heavy,.body,limit:width-80)
                let short = trial.input.size
                let size = short.profile.name+" "+[short.length,short.width,short.height].map { number($0*1e3) }.joined(separator:" × ")
                p.text(size+"   /   "+trial.input.load.support.label+"   /   "+loads(result.beam)+"   /   x = "+number(result.location*1e3),
                       margin,y+15,9.5,.regular,.minor,limit:width)
                let raw = "Raw "+magnitude(trial.raw*1e3,places:5)+"    Zero "+magnitude(trial.instrument.zero*1e3,places:5)+"    Gain "+number(trial.instrument.gain,places:6)
                let dial = "    Calibrated "+magnitude(d.calibrated*1e3,places:5)+" ± "+magnitude(d.bound*1e3,places:5)
                p.text(raw+dial,margin,y+29,10,.regular,.minor,limit:width)
                let discrepancy = "    Residual "+displaySigned(d.residual*1e3,places:5)+"    Error "+(d.percent.map { magnitude($0)+"%" } ?? "undefined")
                p.text("Predicted "+magnitude(d.predicted*1e3,places:5)+discrepancy,margin,y+43,10.5,.medium,.body,limit:width-105)
                p.text(d.compatible ? "Within bound" : "Outside bound",end,y+43,10.5,.medium,d.compatible ? .teal : .amber,align:.right)
                p.line(margin,y+52,end,y+52,.faint)
            }
            if last-start <= 4 && Set(list[start..<last].map(\.source)).count == 1 {
                try residualChart(Array(list[start..<last]),offset:start,y:181+65*Double(last-start))
            }
            _ = paragraph("Simulated examples are synthetic. Manual entries are user-supplied. Residual equals calibrated minus predicted displacement. Error is absolute residual divided by absolute prediction. A zero prediction has no percentage. Bounds exclude model uncertainty. Full inputs are in the notebook CSV.",738,size:10)
        }
    }

    private func notes() throws {
        let note = data.project.note
        guard !note.isEmpty, data.inventory.lines.isEmpty || p.wrap(note,width:width,size:10).count>1 else { return }
        let lines = p.wrap(note,width:width,size:12)
        for start in stride(from:0,to:lines.count,by:34) {
            try begin("Project notes","Annotation",data.project.title)
            for (j,line) in lines[start..<min(start+34,lines.count)].enumerated() {
                p.text(line,margin,151+Double(j)*18.5,12,.regular,.body,limit:width)
            }
        }
    }
}

private extension ReportPDF {
    func sectionChart(_ list:[Variant],y:Double) {
        let columns = min(2,list.count)
        let w = width/Double(columns)
        let shapes = list.map { $0.input.size }
        let maxWidth = shapes.map(\.width).max() ?? 1
        let maxHeight = shapes.map(\.height).max() ?? 1
        let factor = min((w-59)/maxWidth,86/maxHeight)
        p.text("CROSS SECTIONS  /  COMMON SCALE",margin,y,10.5,.heavy,.blue)
        for (k,variant) in list.enumerated() {
            let d = variant.input.size
            let x = margin+Double(k%columns)*w
            let top = y+17+Double(k/columns)*157
            let cx = x+w/2, cy = top+71
            p.box(x+2,top,w-5,149,.shade)
            let (outer,inner) = d.section.contours
            let context = p.context
            context.beginPath()
            for path in [outer,inner] where !path.isEmpty {
                for (j,q) in path.enumerated() {
                    let point = p.xy(cx+q.y*factor,cy-q.x*factor)
                    if j==0 { context.move(to:point) } else { context.addLine(to:point) }
                }
                context.closePath()
            }
            context.setFillColor(PrintInk.blue.color)
            context.fillPath(using:.evenOdd)
            p.text(variant.name,cx,top+18,11,.medium,.body,limit:w-24,align:.center)
            let inertia = magnitude(d.section.inertia*1e12)
            p.text("A = "+magnitude(d.section.area*1e6)+" mm²    /    I = "+inertia+" mm⁴",cx,top+137,10,.regular,.minor,limit:w-22,align:.center)
        }
        if list.count == 2 && list[0].input.load == list[1].input.load && list[0].input.size.length == list[1].input.size.length,
           let a = try? BeamSolution(list[0].input), let b = try? BeamSolution(list[1].input), a.peakDisplacement>0 {
            p.text("SECOND DESIGN RELATIVE TO FIRST",margin,y+211,10.5,.heavy,.blue)
            let mass = 100*(b.mass/a.mass-1)
            let motion = 100*(b.peakDisplacement/a.peakDisplacement-1)
            let rigidity = 100*(b.ei/a.ei-1)
            chips([("Mass",displaySigned(mass)+"%"),("Peak motion",displaySigned(motion)+"%"),("Flexural rigidity",displaySigned(rigidity)+"%")],y+226)
            _ = paragraph("At the same span and loading, bending depends on E times the second moment of area. Mass depends on density and cross-sectional area.",y+312)
        }
    }

    func residualChart(_ list:[Reading],offset:Int,y:Double) throws {
        let rows = try list.map { try $0.result().difference }
        let maxValue = rows.map { (abs($0.residual)+$0.bound)*1e3 }.max() ?? 0
        let limit = maxValue>0 ? 1.1*maxValue : 0.01
        let x = margin+66, w = width-70, h = 158.0, top = y+26
        let spacing = w/Double(list.count)
        p.text("SIGNED RESIDUAL  /  mm",margin,y,10.5,.heavy,.blue)
        p.text(list.first?.source == .simulated ? "SIMULATED EXAMPLES" : "MANUAL READINGS",end,y,10,.medium,.minor,align:.right)
        for k in -2...2 {
            let row = top+h*0.5-Double(k)*h/4
            p.line(x,row,x+w,row,k == 0 ? .minor : .faint)
            p.text(magnitude(0.5*Double(k)*limit,places:4),x-10,row+3,9,.mono,.minor,align:.right)
        }
        for (j,r) in rows.enumerated() {
            let cx = x+(Double(j)+0.5)*spacing, cy = top+h/2
            let dy = r.residual*1e3/limit*h/2
            let bound = r.bound*1e3/limit*h/2
            let cap = min(17,spacing*0.22)
            p.box(cx-cap,min(cy,cy-dy),2*cap,max(0.5,abs(dy)),r.compatible ? .teal : .blue)
            let hi = cy-dy-bound, lo = cy-dy+bound
            p.line(cx,hi,cx,lo,.body,1.3)
            for t in [hi,lo] { p.line(cx-6,t,cx+6,t,.body,1.3) }
            p.text("Trial "+String(j+offset+1),cx,top+h+19,9.5,.medium,.minor,align:.center)
        }
        p.text("Whiskers show the stated calibrated uncertainty on each reading.",margin,top+h+43,10.5,.regular,.minor)
    }
}
