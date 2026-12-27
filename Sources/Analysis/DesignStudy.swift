import Foundation

/// A nil parameter compares the saved configurations. A nil minimum omits the
/// optional fit gate. Project requirements are always evaluated on every row.
struct DesignPlan: Encodable, Sendable, Equatable {
    var parameter:String?
    var lower = 0.0
    var upper = 1.0
    var samples = 9
    var minimum_mm:Double? = 0
    var kernel = true

    static func grid(_ lower:Double,_ upper:Double,_ count:Int) throws -> [Double] {
        try require((2...41).contains(count),"Use 2 to 41 samples, including both endpoints.")
        try require(lower < upper && max(abs(lower),abs(upper)) <= 1e12,"Choose increasing bounds within ±10¹².")
        let step = (upper-lower)/Double(count-1)
        var values = [lower]
        for n in 1..<count {
            let x = n == count-1 ? upper : lower+Double(n)*step
            try require(x > values[n-1],"These samples are too close to distinguish. Increase the range or reduce the count.")
            values.append(x)
        }
        return values
    }

    struct Sample:Sendable,Encodable {
        let label:String
        let value:Double?
    }
    func points(_ book:ParameterBook) throws -> [Sample] {
        if let gap = minimum_mm { try require((0...100000).contains(gap),"Use a minimum gap of 0 to 100,000 mm.") }
        if let parameter {
            try require(book.variables.contains { $0.name == parameter && $0.literal != nil },
                        "Choose a numeric input. A range cannot replace an expression.")
            return try Self.grid(lower,upper,samples).map { Sample(label:entryLabel($0),value:$0) }
        }
        try require(!book.presets.isEmpty,"Save a configuration or choose a numeric input to sweep.")
        return book.presets.map { Sample(label:$0.name,value:nil) }
    }
    func design(_ source:Project,_ point:Sample) throws -> Project {
        guard var book = source.parameters else { throw StudioError("Add project parameters first.") }
        if let parameter, let value = point.value {
            guard let i = book.variables.firstIndex(where:{ $0.name == parameter && $0.literal != nil }) else {
                throw StudioError("The selected input changed.")
            }
            book.variables[i].expression = String(value)
        } else { try book.restore(point.label) }
        return try source.applying(book)
    }
}

struct DesignPoint:Encodable, Sendable, Identifiable {
    let id:Int
    let input:DesignPlan.Sample
    var status = "UNSUPPORTED"
    var revision:String?
    var values:[String:Double]?
    var mass_g:Double?
    var massMethods:[String]?
    var checks:[CheckResult] = []
    var inspection:FitSummary?
    var issue:String?
    var passed:Int { checks.filter { $0.status == "PASS" }.count }
    var summary:String {
        if let issue { return issue }
        var failures = checks.filter { $0.status != "PASS" }.map(\.id)
        if let fit = inspection, fit.status != "PASS" {
            failures.append("Fit · \(fit.overlaps) overlaps, \(fit.insufficient) below limit, \(fit.unsupported) unsupported")
        }
        if checks.isEmpty { failures.append("No requirements") }
        return failures.isEmpty ? "Every requested check passed" : failures.joined(separator:" · ")
    }
    struct FitSummary:Encodable, Sendable {
        let status:String
        let pairs,overlaps,insufficient,touching,unsupported:Int
        init(_ r:FitAudit) {
            status = r.status
            pairs = r.pairs.count
            overlaps = r.overlaps
            insufficient = r.insufficient
            touching = r.touching
            unsupported = r.unsupported
        }
    }
}

struct DesignStudy:Encodable, Sendable {
    let revision:String
    let source:Project
    let plan:DesignPlan
    let baseline_g:Double
    let baselineChecks:[CheckResult]
    let points:[DesignPoint]
    let bestIndex:Int?
    let passing:Int
    let scope = "Independent regenerated designs. Lightest modeled assembly among passing samples, first in a tie. No interpolation or global optimum. An omitted fit result means fit was not requested."
    var best:DesignPoint? { bestIndex.map { points[$0] } }
    init(_ project:Project,_ baseline:Scene,plan:DesignPlan,progress:@Sendable (Int,Int) -> Void = { _,_ in }) throws {
        try Task.checkCancellation()
        let original = try Verification(project,baseline)
        revision = original.revision
        baseline_g = baseline.mass*1000
        baselineChecks = original.results
        source = project
        self.plan = plan
        let samples = try plan.points(project.parameters ?? ParameterBook())
        var results = [DesignPoint]()
        var lightest:Int?
        for (index,input) in samples.enumerated() {
            try Task.checkCancellation()
            var row = DesignPoint(id:index,input:input)
            do {
                let variant = try plan.design(project,input)
                let scene = try Scene.evaluate(variant,previous:baseline)
                try Task.checkCancellation()
                let report = try Verification(variant,scene)
                row.revision = report.revision
                row.values = try variant.parameters?.values()
                row.mass_g = scene.mass*1000
                row.massMethods = Set(scene.production.map { $0.geometry.properties.source }).sorted()
                row.checks = report.results
                if let limit = plan.minimum_mm {
                    let audit = try FitAudit(variant,scene,options:FitOptions(minimum_mm:limit,kernel:plan.kernel))
                    row.inspection = DesignPoint.FitSummary(audit)
                }
                let statuses = [report.status,row.inspection?.status ?? "PASS"]
                row.status = statuses.contains("FAIL") ? "FAIL" : statuses.contains("UNSUPPORTED") ? "UNSUPPORTED" : "PASS"
                if row.status == "PASS", let mass = row.mass_g, mass < (lightest.flatMap { results[$0].mass_g } ?? .infinity) {
                    lightest = index
                }
            } catch {
                try Task.checkCancellation()
                row.issue = error.localizedDescription
            }
            results.append(row)
            progress(index+1,samples.count)
        }
        try Task.checkCancellation()
        points = results
        passing = results.filter { $0.status == "PASS" }.count
        bestIndex = lightest
    }

    func applying(_ index:Int,to current:Project) throws -> Project {
        try require(points.indices.contains(index),"Choose a study row.")
        try require(current == source,"This study belongs to a different project revision. Run the study again.")
        let point = points[index]
        try require(point.status == "PASS" && point.issue == nil,"Only a passing row can be applied here. Review other inputs in Parameters.")
        let result = try plan.design(current,point.input)
        let id = try result.revision
        try require(point.revision == id,"The selected design has changed. Rerun the study.")
        return result
    }

    func csv() throws -> Data {
        let fields = (source.parameters?.variables ?? []).map(\.name)
        let rules = (source.requirements ?? []).map(\.id)
        let base = ["base_revision","sample","label","input","value","revision","status","lightest_pass","mass_g","mass_methods",
                    "checks_passed","checks_total","min_gap_mm","fit_status","pairs","overlaps","below_minimum","unsupported_pairs","notes"]
        let columns = fields.map { "param_"+$0 } + rules.indices.flatMap { ["check_\($0+1)","actual_\($0+1)","unit_\($0+1)","status_\($0+1)"] }
        var table = CSVTable(base+columns)
        func show(_ x:Double?) -> String { x.map { String($0) } ?? "" }
        func count(_ n:Int?) -> String { n.map { String($0) } ?? "" }
        for row in points {
            let f = row.inspection
            var values = [revision,String(row.id+1),CSVTable.label(row.input.label),plan.parameter ?? "",show(row.input.value),
                          row.revision ?? "",row.status,String(row.id == bestIndex),show(row.mass_g),
                          CSVTable.label(row.massMethods?.joined(separator:" / ") ?? "")]
            values += [String(row.passed),String(rules.count),show(plan.minimum_mm),f?.status ?? "",count(f?.pairs),
                       count(f?.overlaps),count(f?.insufficient),count(f?.unsupported),CSVTable.label(row.summary)]
            values += fields.map { show(row.values?[$0]) }
            for j in rules.indices {
                let check = row.checks.indices.contains(j) ? row.checks[j] : nil
                values += [CSVTable.label(rules[j]),show(check?.actual),check?.unit ?? "",check?.status ?? "UNSUPPORTED"]
            }
            try table.row(values)
        }
        return table.data
    }
}
