import Foundation

/// Each case is a separate, simultaneous set of P, q and M. The multiplier
/// applies to its three loads only, never to geometry or support position.
struct NamedLoad: Codable, Equatable, Sendable, Identifiable {
    static let baseName = "Primary"
    var name: String
    var load: BeamCase
    var factor = 1.0
    var id: String { name }
    var effective: BeamCase {
        var result = load
        result.force *= factor
        result.distributed *= factor
        result.couple *= factor
        return result
    }
    static func validate(_ cases:[NamedLoad]) throws {
        try require(cases.count <= 16,"Use at most 16 additional load cases per beam.")
        var names: Set<String> = [baseName]
        for c in cases {
            try validateText(c.name,"Load case",max:48)
            try require(c.name == c.name.trimmingCharacters(in:.whitespaces) && names.insert(c.name).inserted,
                        "Name each case uniquely. Primary is reserved.")
            try require(c.factor > 0 && c.factor <= 100,"Use a positive load factor up to 100.")
            try c.load.validate()
            try c.effective.validate()
        }
    }
}

extension Part {
    var scenarios:[NamedLoad] {
        get { loadCases ?? [] }
        set { loadCases = newValue.isEmpty ? nil : newValue }
    }
    mutating func promoteCase(_ name:String) throws {
        guard let index = scenarios.firstIndex(where:{ $0.name == name }) else { throw StudioError("Select another case first.") }
        let previous = load ?? BeamCase()
        let promoted = scenarios[index]
        load = promoted.effective
        var n = 1
        while scenarios.contains(where:{ $0.name == "Previous primary \(n)" }) { n += 1 }
        scenarios[index] = NamedLoad(name:"Previous primary \(n)",load:previous)
        parameterCode = nil
    }
}

enum EnvelopeField: String, CaseIterable, Sendable, Identifiable {
    case displacement = "Travel", stress = "Stress", moment = "Moment"
    var id:String { rawValue }
    var unit:String {
        switch self { case .displacement:"mm"; case .stress:"MPa"; case .moment:"N·m" }
    }
    func station(_ s:BeamStation) -> Double {
        switch self { case .displacement:s.displacement*1000; case .stress:s.stress/1e6; case .moment:s.moment }
    }
    func peak(_ b:BeamSolution) -> Double {
        switch self { case .displacement:b.peakDisplacement*1000; case .stress:b.peakStress/1e6; case .moment:b.peakMoment }
    }
    func location(_ b:BeamSolution) -> Double { self == .displacement ? b.bendLocation : b.momentLocation }
}

struct LoadEnvelope: Sendable {
    struct Row: Identifiable, Sendable {
        var id:String { definition.name }
        let definition: NamedLoad
        let solution: BeamSolution
    }
    struct Sample: Encodable, Sendable {
        let x_mm:Double
        let min_mm, max_mm, min_MPa, max_MPa, min_Nm, max_Nm:Double
    }
    struct Peak: Encodable, Sendable {
        let name:String
        let value:Double
        let x_mm:Double
        let unit:String
    }
    struct Result: Encodable, Sendable {
        let definition:NamedLoad
        let effective:BeamCase
        let tip_mm, peak_mm, peak_MPa, peak_Nm, left_N, right_N, fixed_Nm:Double
        let warnings:[String]
    }
    struct Report: Encodable, Sendable {
        let revision:String
        let part:Part
        let method = "Independent Euler–Bernoulli 0.3 solutions, signed station ranges and absolute analytical peaks. No self-weight or contact."
        let status:String
        let travel,stress,moment:Peak
        let cases:[Result]
        let stations:[Sample]
    }

    let part:Part
    let rows:[Row]
    var span:Double { part.size.length }
    var warnings:[String] { rows.flatMap { row in row.solution.warnings.map { row.id+" · "+$0 } } }
    init(_ part:Part) throws {
        let input = try BeamInput(part)
        try NamedLoad.validate(part.scenarios)
        self.part = part
        let cases = [NamedLoad(name:NamedLoad.baseName,load:input.load)] + part.scenarios
        rows = try cases.map { c in
            var b = input
            b.load = c.effective
            return Row(definition:c,solution:try BeamSolution(b))
        }
    }
    func peak(_ field:EnvelopeField) -> Peak {
        // rows always contains Primary. Deterministically retain the first tie.
        let r = rows.dropFirst().reduce(rows[0]) { best,row in
            field.peak(row.solution) > field.peak(best.solution) ? row : best
        }
        return Peak(name:r.id,value:field.peak(r.solution),x_mm:field.location(r.solution)*1000,unit:field.unit)
    }
    var positions:[Double] {
        var locations = Set((0...120).map { Double($0)/120 * span })
        for row in rows {
            let b = row.solution
            locations.formUnion([b.a,b.bendLocation,b.momentLocation])
        }
        return locations.sorted()
    }
    func sample(_ x:Double) -> Sample {
        var low = SIMD3<Double>(repeating:.infinity), high = -low
        for row in rows {
            let s = row.solution.at(x)
            let values = V3(s.displacement*1000,s.stress/1e6,s.moment)
            for j in 0..<3 {
                low[j] = min(low[j],values[j])
                high[j] = max(high[j],values[j])
            }
        }
        return Sample(x_mm:x*1000,min_mm:low.x,max_mm:high.x,min_MPa:low.y,max_MPa:high.y,min_Nm:low.z,max_Nm:high.z)
    }
    func report(_ revision:String) -> Report {
        let results = rows.map { row in
            let b = row.solution
            return Result(definition:row.definition,effective:b.load,tip_mm:b.tip*1000,peak_mm:b.peakDisplacement*1000,
                          peak_MPa:b.peakStress/1e6,peak_Nm:b.peakMoment,left_N:b.leftReaction,right_N:b.rightReaction,
                          fixed_Nm:b.rootMoment,warnings:b.warnings)
        }
        return Report(revision:revision,part:part,status:warnings.isEmpty ? "CALCULATED" : "REVIEW",
                      travel:peak(.displacement),stress:peak(.stress),moment:peak(.moment),cases:results,stations:positions.map(sample))
    }
    func csv(_ revision:String) throws -> Data {
        var table = CSVTable(["revision","part","case","support","factor","effective_force_N","x_fraction","effective_N_m","effective_end_Nm",
                              "span_mm","I_mm4","E_GPa","tip_mm","peak_abs_mm","travel_x_mm","peak_abs_MPa","stress_x_mm","left_N","right_N","fixed_Nm","warnings"])
        for r in rows {
            let b = r.solution, l = b.load
            let values = [r.definition.factor,l.force,l.fraction,l.distributed,l.couple,span*1000,b.section.inertia*1e12,
                          part.material.modulus/1e9,b.tip*1000,b.peakDisplacement*1000,b.bendLocation*1000,b.peakStress/1e6,
                          b.momentLocation*1000,b.leftReaction,b.rightReaction,b.rootMoment]
            let prefix = [revision,part.id.uuidString,CSVTable.label(r.id),l.support.rawValue]
            try table.row(prefix + values.map { String($0) } + [CSVTable.label(b.warnings.joined(separator:" | "))])
        }
        return table.data
    }
}

/// Preserve exact load and critical stations in addition to the regular sweep.
/// The vertical marker always evaluates the solver at the cursor position.
struct EnvelopeSeries {
    let positions:[Double]
    let curves:[[Double]]
    let low,high:[Double]
    let floor,step:Double
    let ticks:Int
    init(_ study:LoadEnvelope,_ field:EnvelopeField) {
        let xs = study.positions
        let curves = study.rows.map { row in xs.map { field.station(row.solution.at($0)) } }
        let lo = xs.indices.map { index in curves.map { $0[index] }.min() ?? 0 }
        let hi = xs.indices.map { index in curves.map { $0[index] }.max() ?? 0 }
        let smallest = min(lo.min() ?? 0,0), largest = max(hi.max() ?? 0,0)
        let interval = max(largest-smallest,1e-12)/4
        let decade = pow(10.0,Foundation.floor(log10(interval)))
        let step = [1.0,2.0,2.5,5.0,10.0].first(where:{ $0*decade >= interval }) ?? 10
        let spacing = largest == smallest ? 0.5 : step*decade
        let first = largest == smallest ? -1 : Foundation.floor(smallest/spacing)*spacing
        self.positions = xs.map { $0/study.span }
        self.curves = curves
        self.low = lo
        self.high = hi
        self.floor = first
        self.step = spacing
        self.ticks = largest == smallest ? 4 : max(1,Int(ceil((largest-first)/spacing - 1e-12)))
    }
}
