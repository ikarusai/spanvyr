import Foundation
import CoreGraphics
import simd

/// A4 appendices for the shared engineering report and the three standalone
/// reports. The page data always comes from the exact frozen revision.
struct StudyPages {
    let p:Paper
    let title,revision:String
    private let margin = 38.0
    var width:Double { p.width - 2*margin }
    var end:Double { p.width - margin }

    static func make(_ name:String,_ revision:String,_ draw:(StudyPages) throws -> Void) throws -> Data {
        let page = try Paper(widthMM:210,heightMM:297,title:name+" - SPANVYR study")
        try draw(StudyPages(p:page,title:name,revision:revision))
        return try page.close()
    }

    private func start(_ category:String,_ heading:String,_ sub:String) throws {
        try Task.checkCancellation()
        p.page()
        p.wordmark(margin,45)
        p.text(category.uppercased(),end,45,10,.heavy,.blue,limit:270,align:.right)
        p.text(heading,margin,81,22,.heavy,.body,limit:width)
        p.text(sub,margin,104,10.5,.regular,.minor,limit:width)
        p.line(margin,119,end,119,.blue,1.25)
        p.reportFooter(revision,margin:margin)
    }

    private func metrics(_ fields:[(String,String,String)]) {
        let w = width / Double(fields.count)
        p.box(margin,137,width,67,.shade)
        for (j,f) in fields.enumerated() {
            let x = margin+Double(j)*w
            if j != 0 { p.line(x,146,x,195,.border) }
            p.text(f.0,x+11,154,9.5,.medium,.minor,limit:w-20)
            p.text(f.1,x+11,176,15,.heavy,.body,limit:w-20)
            p.text(f.2,x+11,192,9,.medium,.blue,limit:w-20)
        }
    }
    private func row(_ fields:[String],_ widths:[Double],_ y:Double,head:Bool = false,tints:[Int:PrintInk] = [:]) {
        var x = margin
        if head { p.box(x,y-15,width,23,.shade) }
        for (j,item) in fields.enumerated() {
            let w = j == fields.count-1 ? end-x : widths[j]
            let face:PaperFont = head ? .medium : (j == 0 || tints[j] != nil ? .medium : .mono)
            var value = item
            var size = head ? 9.1 : 9.35
            // Keep the sign and exponent visible when a narrow column needs
            // scientific notation. Only reduce precision in numeric columns.
            if !head, j > 0, face == .mono, let number = Double(item), number.isFinite {
                func fitted() -> Double { (w-9)/(0.61*Double(value.count)) }
                for digits in [5,4,3] where fitted() < 8 { value = String(format:"%.*g",digits,number) }
                size = min(size,fitted())
            }
            p.text(value,x+5,y,size,face,tints[j] ?? (head ? .minor : .body),limit:w-9)
            x += w
        }
    }
    private func ink(_ status:String) -> PrintInk {
        switch status {
        case "PASS","CALCULATED":.teal
        case "FAIL":.fail
        default:.amber
        }
    }
    private func n(_ x:Double) -> String { String(format:"%.6g",x) }
    private func note(_ message:String,_ y:Double,_ color:PrintInk = .minor) -> Double {
        var top = y
        for line in p.wrap(message,width:width,size:10) {
            p.text(line,margin,top,10,.regular,color,limit:width)
            top += 14
        }
        return top
    }

    func requirements(_ report:Verification) throws {
        func open() throws { try start("Design requirements",title,report.scope) }
        try open()
        let count = report.results.count
        let passed = report.results.filter { $0.status == "PASS" }.count
        let unknown = report.results.filter { $0.status == "UNSUPPORTED" }.count
        metrics([("Overall result",report.status,"Project requirements"),("Passed","\(passed) of \(count)","\(unknown) unsupported"),
                 ("Model format",String(report.inputs.version),"\(report.inputs.parts.count) sources")])
        var top = 232.0
        for r in report.results {
            let lines = p.wrap(r.explanation,width:width,size:9.5)
            let height = 67.0+13*Double(min(3,lines.count))
            if top+height > 765 { try open(); top = 146 }
            let color = ink(r.status)
            p.text(r.id,margin,top,12.5,.heavy,.body,limit:width-108)
            p.text(r.status,end,top,10.5,.heavy,color,align:.right)
            let check = r.requirement
            let label = check.metric.worldAxis == nil ? report.inputs.part(check.part)?.name ?? "Missing component" : "Assembly"
            let actual = r.actual.map(n) ?? "n/a"
            let comparison = "\(actual) \(r.unit)   \(r.relation)   \(n(check.expected)) \(r.unit)   ± \(n(check.tolerance)) \(r.unit)"
            p.text(label,margin,top+17,10.5,.medium,.minor,limit:182)
            p.text(comparison,end,top+17,10,.mono,.body,limit:width-190,align:.right)
            p.text(r.method,margin,top+34,9.5,.regular,.minor,limit:width)
            for (j,line) in lines.prefix(3).enumerated() {
                let detail = j == 2 && lines.count > 3 ? "Further warnings in the JSON report." : line
                p.text(detail,margin,top+49+13*Double(j),9.5,.medium,color,limit:width)
            }
            p.line(margin,top+height-18,end,top+height-18,.faint)
            top += height
        }
        if count == 0 { _ = note("No requirements are defined.",top) }
    }

    func parameters(_ book:ParameterBook) throws {
        let values = try book.values(), usage = try book.usage(values)
        let fields = [146.0,208,99]
        func open() throws {
            try start("Project parameters",title,"\(values.count) values   /   \(book.links.count) linked fields   /   \(book.presets.count) configurations")
            row(["Name","Formula","Value","Uses"],fields,147,head:true)
        }
        try open()
        var top = 176.0
        for v in book.variables {
            if top > 707 { try open(); top = 176 }
            row([v.name,v.expression,n(values[v.name] ?? 0),String(usage[v.name]?.count ?? 0)],fields,top,tints:[2:v.literal == nil ? .blue : .body])
            p.line(margin,top+10,end,top+10,.faint)
            top += 28
        }
        top = note("Uses count all linked fields, including indirect references. Linked sizes and local offsets are in mm. The parameter JSON contains the full formulas, targets and presets.",top+4)
        if !book.presets.isEmpty {
            for (j,item) in book.presets.enumerated() {
                if top > 679 || j == 0 {
                    if top > 679 {
                        try start("Project parameters",title,"Saved numeric inputs and configuration names")
                        top = 128
                    }
                    top += 22
                    p.text("Configurations",margin,top,13,.heavy)
                    top += 26
                }
                p.text(item.name,margin,top,11,.medium,.body,limit:width-95)
                if book.matches(item) { p.text("CURRENT",end,top,9.5,.heavy,.teal,align:.right) }
                let summary = item.inputs.keys.sorted().map { $0+" = "+n(item.inputs[$0] ?? 0) }.joined(separator:"     ")
                p.text(summary,margin,top+16,9.5,.mono,.minor,limit:width)
                top += 42
            }
        }
    }

    func cases(_ envelope:LoadEnvelope) throws {
        func open() throws {
            try start("Load envelope",envelope.part.name,title+"   /   "+millimetres(envelope.span)+"   /   "+envelope.part.material.name)
        }
        try open()
        metrics(EnvelopeField.allCases.map { field in
            let peak = envelope.peak(field)
            return ("Peak "+field.rawValue.lowercased(),n(peak.value)+" "+peak.unit,peak.name+" at "+n(peak.x_mm)+" mm")
        })
        p.text("Signed travel across the span",margin,231,12.5,.heavy)
        let status = envelope.warnings.isEmpty ? "CALCULATED" : "REVIEW"
        p.text(status,end,231,10,.heavy,ink(status),align:.right)
        rangePlot(envelope)
        let subtitle = "Travel and station in mm. Positive travel is down. Blue marks the governing case. Shading shows the range."
        p.text(subtitle,margin,424,9.7,.regular,.minor,limit:width)
        let cols = [102.0,52,64,48,64,61,65]
        func heading(_ y:Double) {
            row(["Case","Factor","P (N)","x (%)","q (N/m)","M (Nm)","mm","MPa"],cols,y,head:true)
        }
        heading(453)
        var top = 482.0
        for item in envelope.rows {
            let b = item.solution
            let warnings = b.warnings.flatMap { p.wrap($0,width:width-10,size:9.3) }
            let height = 50+Double(warnings.count)*13
            if top+height > 750 { try open(); heading(147); top = 176 }
            row([item.id,n(item.definition.factor),n(b.load.force),n(b.load.fraction*100),n(b.load.distributed),
                 n(b.load.couple),n(b.peakDisplacement*1000),n(b.peakStress/1e6)],cols,top)
            let reactions = "Left "+n(b.leftReaction)+" N   /   Right "+n(b.rightReaction)+" N   /   Fixed moment "+n(b.rootMoment)+" Nm"
            p.text(b.load.support.label+"   /   "+reactions,margin+5,top+16,9.5,.regular,.minor,limit:width-10)
            for (j,line) in warnings.enumerated() {
                p.text(line,margin+5,top+31+Double(j)*13,9.3,.regular,.amber,limit:width-10)
            }
            p.line(margin,top+height-17,end,top+height-17,.faint)
            top += height
        }
        if top > 685 { try open(); top = 145 }
        let section = envelope.rows[0].solution.section
        top = note("Independent Euler-Bernoulli cases. The table uses factored forces and moments, with absolute analytical peaks. Positive end moments act clockwise. No self-weight or contact.",top+3)
        _ = note("Uniform beam   /   E = "+n(envelope.part.material.modulus/1e9)+" GPa   /   I = "+n(section.inertia*1e12)+" mm⁴",top+3)
    }

    private func rangePlot(_ envelope:LoadEnvelope) {
        let data = EnvelopeSeries(envelope,.displacement)
        let left = margin+54, w = width-69
        func x(_ f:Double) -> Double { left+w*f }
        func y(_ value:Double) -> Double { 380-125*(value-data.floor)/(data.step*Double(data.ticks)) }
        for j in 0...data.ticks {
            let n = data.floor+Double(j)*data.step
            p.line(left,y(n),left+w,y(n),.faint)
            p.text(String(format:"%.3g",abs(n) < data.step*1e-8 ? 0 : n),left-8,y(n)+3,8.7,.mono,.minor,limit:49,align:.right)
        }
        for j in 0...4 {
            let f = Double(j)/4
            p.line(x(f),255,x(f),380,.faint)
            p.text(n(envelope.span*1000*f),x(f),397,8.7,.mono,.minor,limit:50,align:.center)
        }
        let ctx = p.context
        ctx.saveGState()
        ctx.setFillColor(PrintInk.envelope.color)
        for j in data.positions.indices {
            let at = p.xy(x(data.positions[j]),y(data.high[j]))
            if j == 0 { ctx.move(to:at) } else { ctx.addLine(to:at) }
        }
        for j in data.positions.indices.reversed() { ctx.addLine(to:p.xy(x(data.positions[j]),y(data.low[j]))) }
        ctx.closePath()
        ctx.fillPath()
        let key = envelope.peak(.displacement).name
        let order = data.curves.indices.filter { envelope.rows[$0].id != key } + data.curves.indices.filter { envelope.rows[$0].id == key }
        for index in order {
            let governing = envelope.rows[index].id == key
            ctx.setStrokeColor((governing ? PrintInk.blue : .minor).color)
            ctx.setLineWidth(governing ? 1.8 : 0.9)
            ctx.setLineDash(phase:0,lengths:governing ? [] : [4,3])
            for j in data.positions.indices {
                let point = p.xy(x(data.positions[j]),y(data.curves[index][j]))
                if j == 0 { ctx.move(to:point) } else { ctx.addLine(to:point) }
            }
            ctx.strokePath()
        }
        ctx.restoreGState()
    }
}

extension StudyPages {
    func study(_ study:DesignStudy) throws {
        let plan = study.plan
        let range = plan.parameter.map { $0+" from "+n(plan.lower)+" to "+n(plan.upper) } ?? "Saved configurations"
        let limit = plan.minimum_mm.map { "Minimum gap "+n($0)+" mm" } ?? "Fit omitted"
        let cols = [122.0,88,68,93]
        func open() throws { try start("Design study",title,range+"   /   "+limit) }
        func heading(_ y:Double) {
            row([plan.parameter ?? "Configuration","Result","Checks","Fit","Mass (g)"],cols,y,head:true)
        }
        try open()
        metrics([("Passing designs","\(study.passing) of \(study.points.count)","All requested checks"),
                 ("Lightest pass",study.best?.input.label ?? "None",study.best?.mass_g.map { n($0)+" g" } ?? "Review the results"),
                 ("Current mass",n(study.baseline_g)+" g","Production assembly")])
        p.text("Modeled mass by sample",margin,232,12.5,.heavy)
        p.text("Green passes   /   Red fails   /   Amber needs review",end,232,9.3,.regular,.minor,align:.right)
        let massLimit = max(study.points.compactMap(\.mass_g).max() ?? 0,1e-20)
        let step = (width-65)/Double(study.points.count)
        let bar = min(62,step*0.64)
        for k in 0...2 {
            let y = 350.0-45.0*Double(k)
            p.line(margin+59,y,end,y,.faint)
            p.text(String(format:"%.4g",massLimit*Double(k)/2),margin+52,y+3,8.7,.mono,.minor,limit:51,align:.right)
        }
        for r in study.points {
            let x = margin+59+step*(Double(r.id)+0.5)
            if let mass = r.mass_g {
                let h = 90*mass/massLimit
                p.box(x-bar/2,350-h,bar,h,ink(r.status))
            } else { p.text("?",x,345,9,.heavy,.amber,align:.center) }
            if step >= 42 || r.id % 5 == 0 {
                let label = step >= 42 ? r.input.label : "#\(r.id+1)"
                p.text(label,x,365,8.5,.medium,.minor,limit:step >= 42 ? step-3 : 38,align:.center)
            }
        }
        let info = "Mass in g. Unbuilt samples have no bar. Only passing designs are ranked. The lightest sampled design is not a continuous optimum."
        _ = note(info,390)
        heading(437)
        var top = 466.0
        for point in study.points {
            if top+52 > 767 { try open(); heading(147); top = 176 }
            let status = point.inspection?.status
            let label = "#\(point.id+1)  "+point.input.label
            let target = point.mass_g.map(n) ?? "n/a"
            let mass = target+(point.id == study.bestIndex ? "  BEST" : "")
            row([label,point.status,"\(point.passed)/\(study.baselineChecks.count)",status ?? "n/a",mass],cols,top,
                tints:[1:ink(point.status),3:status.map(ink) ?? .minor,4:point.id == study.bestIndex ? .teal : .body])
            let ref = point.revision.map { String($0.prefix(12)) } ?? "unbuilt"
            p.text(ref+"   /   "+point.summary,margin+5,top+16,9.5,.regular,.minor,limit:width-10)
            p.line(margin,top+29,end,top+29,.faint)
            top += 46
        }
        if top > 711 { try open(); top = 145 }
        _ = note("Each sample uses the same project requirements. The first equal-mass pass wins. See the JSON export for the full input set, individual results and revision of each design.",top)
    }

    func inspection(_ audit:FitAudit) throws {
        let cols = [139.0,139,95,70]
        let minimum = n(audit.options.minimum_mm)
        let scope = "Minimum gap "+minimum+" mm   /   "+String(audit.instances.count)+" production instances   /   "+String(audit.pairs.count)+" measured or classified pairs"
        func open() throws { try start("Interference",title,scope) }
        try open()
        metrics([("Fit result",audit.status,"\(audit.unsupported) unsupported"),("Overlaps",String(audit.overlaps),"Positive shared volume"),
                 ("Below limit",String(audit.insufficient),"\(audit.touching) allowed contacts")])
        var top = note("Includes hidden instances. Boolean tools are excluded. Positive common volume fails at any gap limit. A nonzero minimum also flags contact. The model is undeformed.",228)
        if let first = audit.pairs.first, let section = first.box {
            draw(section,audit.instances[first.a].title,audit.instances[first.b].title,top+15)
            top += 199
        }
        let issues = audit.pairs.filter { $0.fails || $0.kind == .unknown }
        let focus = issues.isEmpty ? Array(audit.pairs.prefix(9)) : Array(issues.prefix(60))
        let result = issues.isEmpty ? "First \(focus.count) pairs in inspection order" : "Showing \(focus.count) of \(issues.count) conflicts and unresolved pairs"
        p.text(result,margin,top+11,11,.heavy)
        func heading(_ y:Double) {
            row(["First","Second","Result","Gap mm","Shared mm³"],cols,y,head:true)
        }
        heading(top+40)
        top += 69
        for pair in focus {
            if top+50 > 755 { try open(); heading(147); top = 176 }
            let first = audit.instances[pair.a], second = audit.instances[pair.b]
            let gap = pair.gap_mm.map(n) ?? pair.lowerBound_mm.map { "≥"+n($0) } ?? "n/a"
            let color:PrintInk = pair.fails ? .fail : (pair.kind == .unknown ? .amber : .teal)
            row([first.title,second.title,pair.kind.rawValue,gap,pair.common_mm3.map(n) ?? "n/a"],cols,top,tints:[2:color])
            let ids = "#\(pair.a+1) · \(first.part.uuidString.suffix(8)) / #\(pair.b+1) · \(second.part.uuidString.suffix(8))"
            p.text(ids+"   /   "+pair.method,margin+5,top+15,9.4,.regular,.minor,limit:width-10)
            p.line(margin,top+25,end,top+25,.faint)
            top += 41
        }
        if top > 710 { try open(); top = 145 }
        _ = note("A ≥ sign marks a conservative lower bound. The pair table is a summary. CSV and JSON contain every pair, source ID and method. Solid operations use OCCT model tolerances.",top+4)
    }

    private func draw(_ box:BoxOverlap,_ first:String,_ second:String,_ top:Double) {
        let xAxis = box.moveAxis, yAxis = box.vertical, normal = box.normal
        let u = xAxis.index, v = yAxis.index
        let lo = simd_min(box.aLow_mm,box.bLow_mm), hi = simd_max(box.aHigh_mm,box.bHigh_mm)
        let center = (lo+hi)/2
        let scale = min((width-70)/(hi[u]-lo[u]),100/(hi[v]-lo[v]))
        func x(_ n:Double) -> Double { p.width/2+(n-center[u])*scale }
        func y(_ n:Double) -> Double { top+74-(n-center[v])*scale }
        func rect(_ low:V3,_ high:V3,_ fill:PrintInk,_ stroke:PrintInk) {
            let w = (high[u]-low[u])*scale, h = (high[v]-low[v])*scale
            p.box(x(low[u]),y(high[v]),w,h,fill)
            p.outline(x(low[u]),y(high[v]),w,h,stroke,1.0)
        }
        p.text("A   "+first,margin,top,11,.heavy,.fail,limit:169)
        p.text("B   "+second,margin+177,top,11,.heavy,.blue,limit:171)
        let plane = normal.rawValue+" = "+n(box.center[normal.index])+" mm"
        p.text(plane,end,top,10,.mono,.minor,limit:158,align:.right)
        rect(box.aLow_mm,box.aHigh_mm,.lightRed,.fail)
        rect(box.bLow_mm,box.bHigh_mm,.envelope,.blue)
        rect(simd_max(box.aLow_mm,box.bLow_mm),simd_min(box.aHigh_mm,box.bHigh_mm),.overlap,.amber)
        let d = box.common_mm
        let xyz = [d.x,d.y,d.z].map(n).joined(separator:" × ")
        let label = "\(xAxis.rawValue) / \(yAxis.rawValue) section   ·   XYZ overlap \(xyz) mm   ·   \(n(box.volume)) mm³"
        p.text(label,p.width/2,top+144,10.5,.medium,.body,limit:width,align:.center)
        let offset = displaySigned(box.moveBToContact_mm,places:6)
        p.text("B reaches contact at a shift of \(offset) mm along \(xAxis.rawValue). This is a pair-only result.",p.width/2,top+161,
               10,.regular,.minor,limit:width,align:.center)
    }
}
