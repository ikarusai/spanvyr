import Foundation
import PDFKit

extension Checks {
    @MainActor mutating func studyPDFTests() throws {
        let source = Example.gantry.project()
        let scene = try Scene.evaluate(source)
        let stamp = try source.revision
        let beam = try checked(source.parts.first)
        let snap = OutputSnapshot(project:source,scene:scene,selected:beam.id,scope:.assembly)
        let report = try checked(PDFDocument(data:ReportPDF.make(snap)))
        let printed = try checked(report.string)
        let cover = try checked(report.page(at:0)?.string)
        check(cover.contains("Primary loads") && cover.contains("Load envelope") && cover.contains("0.2856"),"separate primary result from case envelope")
        check(printed.contains("Guide clearance") && printed.contains("Shared volume") && printed.contains("720"),"PDF overlap failure and common volume")
        check(printed.contains("running_gap") && printed.contains("span / 2") && printed.contains("Long span"),"PDF variable table")
        check(printed.contains("Centre lift") && printed.contains("Distributed") && printed.contains("0.501961"),"PDF load envelope")
        check(printed.contains(stamp) && report.pageCount >= 5,"revision and appendices in engineering PDF")
        for index in 0..<report.pageCount {
            let text = try checked(report.page(at:index)?.string)
            check(text.contains(stamp) && text.contains("No safety certification"),"scope and revision on engineering page \(index+1)")
        }
        let compare = try DesignStudy(source,scene,plan:DesignPlan())
        let study = try checked(PDFDocument(data:StudyPages.make(source.title,stamp) { try $0.study(compare) }))
        let history = try checked(study.string)
        check(history.contains("BEST") && history.contains("Tight fit") && history.contains("Worst travel"),"design study rankings in PDF")
        check(history.contains(String((compare.best?.revision ?? "").prefix(12))),"study row has independent revision")
        let audit = try FitAudit(source,scene)
        let inspection = try checked(PDFDocument(data:StudyPages.make(source.title,stamp) { try $0.inspection(audit) }))
        let summary = try checked(inspection.string)
        check(summary.contains("210") && summary.contains("Front guide") && summary.contains("Rear guide"),"inspection PDF table")
        check(summary.contains("00000001") && summary.contains("00000016") && summary.contains("00000017"),"distinguish pairs with the same UUID prefix")
        check(summary.contains("36 × 20 × 1") && summary.contains("along Z"),"section diagram dimensions and axis")
        let varied = try DesignStudy(source,scene,plan:DesignPlan(parameter:"running_gap",lower:-1,upper:3,samples:41))
        let sweep = try checked(PDFDocument(data:StudyPages.make(source.title,stamp) { try $0.study(varied) }))
        let last = try checked(sweep.page(at:sweep.pageCount-1)?.string).split(whereSeparator:\.isWhitespace).joined(separator:" ")
        check(sweep.pageCount >= 3 && last.contains("#41 3 PASS 4/4"),"last sample printed after pagination")
        var loaded = beam
        loaded.scenarios = (1...16).map { NamedLoad(name:"Test condition \($0)",load:BeamCase(support:.simple,force:Double($0),fraction:0.5)) }
        loaded.scenarios[15].load.force = 9000
        let cases = try LoadEnvelope(loaded)
        let pages = try checked(PDFDocument(data:StudyPages.make(source.title,stamp) { try $0.cases(cases) }))
        check(pages.pageCount >= 2 && pages.string?.contains("Test condition 16") == true,"all 17 cases paginate")
        check(pages.string?.contains("Small-deflection") == true && pages.string?.contains("REVIEW") == true,"warnings included")
        for j in 0..<pages.pageCount {
            let text = try checked(pages.page(at:j)?.string)
            check(text.contains(stamp) && text.contains("LOAD ENVELOPE"),"repeated revision and case header")
            check(text.contains("Signed travel across the span") == (j == 0),"chart occurs once")
        }
        try pages.dataRepresentation()?.write(to:URL(fileURLWithPath:"Build/Case-capacity.pdf"))
        var dense = source
        dense.requirements = (1...128).map { Requirement(id:"Rule \($0)",part:beam.id,metric:.caseTravel,expected:0.4) }
        let stress = try checked(PDFDocument(data:ReportPDF.make(OutputSnapshot(project:dense,scene:Scene.evaluate(dense),selected:beam.id,scope:.assembly))))
        check(stress.pageCount > 15 && stress.string?.contains("Rule 128") == true,"last named rule paginates")
    }
}
