import Foundation
import CoreGraphics
import PDFKit

extension Checks {
    @MainActor mutating func pdfTests() throws {
        let scale = DrawingPDF.fittingScale(span:V3(0.24,0.024,0.038),left:557,right:328,vertical:203)
        near(scale,0.8,"common ratio from physical points")
        for example in [Example.rig,.coupon,.bridge,.bracket,.flange] {
            if example == .flange && !CommandLine.arguments.contains("--kernel") { continue }
            var p = example.project()
            if example == .bracket {
                p.note = String(repeating:"Long engineering annotation with line breaks and units in mm.\n",count:25)+"End note"
            }
            let scene = try Scene.evaluate(p)
            let snapshot = OutputSnapshot(project:p,scene:scene,selected:p.parts.first?.id,scope:example == .rig ? .assembly : .component)
            let pdf = try DrawingPDF.make(snapshot,geometry:DrawingGeometry(snapshot.bodies))
            let file = URL(fileURLWithPath:"Build/Drawing-"+String(describing:example)+".pdf")
            try pdf.write(to:file)
            let doc = try checked(PDFDocument(data:pdf))
            check(doc.pageCount == (example == .bracket ? 2:1),"drawing page count")
            let page = try checked(doc.page(at:0))
            let lines = try checked(page.string)
            near(page.bounds(for:.mediaBox).width,420*72/25.4,"A3 landscape",absTol:0.01)
            for title in ["FRONT","TOP","RIGHT","SCALE","DIMENSIONS","SPANVYR"] { check(lines.contains(title),"extract "+title) }
            if example == .flange { check(lines.contains("D 32") && lines.contains("D 10") && lines.contains("-45"),"feature hole diameters and centres") }
            if example == .coupon { check(lines.contains("100") && lines.contains("20") && lines.contains("11"),"coupon dimensions") }
            if example == .bracket { check(doc.string?.contains("End note") == true,"long annotation preserved") }
        }
    }
}

extension Checks {
    @MainActor mutating func reportTests() throws {
        let demo = try Fixtures.review()
        for (name,project,count) in [("Review",demo,4),("Bridge",Example.bridge.project(),2),
                                      ("Bracket",Example.bracket.project(),2),("Coupon",Example.coupon.project(),2)] {
            let snapshot = try OutputSnapshot(project:project,scene:Scene.evaluate(project),selected:project.parts.first?.id,scope:.assembly)
            let pdf = try ReportPDF.make(snapshot)
            try pdf.write(to:URL(fileURLWithPath:"Build/Report-"+name+".pdf"))
            let doc = try checked(PDFDocument(data:pdf))
            check(doc.pageCount == count,"report page count "+name+" got \(doc.pageCount)")
            let text = try checked(doc.string)
            check(text.contains(project.title) && text.contains("Bill of materials"),"report text and bill")
            if name == "Review" {
                check(text.contains("SIMULATED") && !text.contains("MANUAL"),"synthetic provenance")
                check(text.contains("Thin flanges") && text.contains("43.30 g"),"captured variants")
                check(text.contains("0.025") && text.contains("Outside bound"),"residual and interval")
            }
            if name == "Bridge" { check(text.contains("Axial") && text.contains("Planar axial rods"),"rod summary") }
            if name == "Bracket" { check(text.contains("Static analysis unavailable"),"unsupported geometry has no invented response") }
            if name == "Coupon" { check(text.contains("0.6011") && text.contains("L/h"),"analytical reference and slenderness warning") }
        }
        for (parts,variants,readings,pages) in [(49,13,19,9),(24,12,9,4),(1,0,0,2)] {
            var p = demo
            p.note = ""
            p.parts = (0..<parts).map { j in var q = Part.make(.beam); q.name = "Beam \(j+1)"; return q }
            p.variants = (0..<variants).map { j in var q = demo.variants[0]; q.id = UUID(); q.name = "Design \(j+1)"; return q }
            p.readings = (0..<readings).map { j in var q = demo.readings[0]; q.id = UUID(); q.name = "Example \(j+1)"; return q }
            let snapshot = try OutputSnapshot(project:p,scene:Scene.evaluate(p),selected:p.parts[0].id,scope:.assembly)
            let pdf = try ReportPDF.make(snapshot)
            let doc = try checked(PDFDocument(data:pdf))
            check(doc.pageCount == pages,"pagination \(pages) got \(doc.pageCount)")
            let full = try checked(doc.string)
            if variants>0 { check(full.contains("Design \(variants)"),"last variant printed") }
            if readings>0 { check(full.contains("Example \(readings)"),"last trial printed") }
            if readings == 9 { try pdf.write(to:URL(fileURLWithPath:"Build/Capacity.pdf")) }
        }
    }
}
