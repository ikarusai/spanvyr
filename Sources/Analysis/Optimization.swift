import Foundation

struct SweepAxis: Codable, Equatable, Sendable {
    var min, max, step: Double
    func count() throws -> Int {
        try require((0.00001...10).contains(min) && (min...10).contains(max) && (1e-6...10).contains(step),
                    "A search range requires positive endpoints in order and a positive step.")
        let n = Int(floor((max-min)/step+1e-9))+1
        try require(n>0 && n<=100,"Limit each axis to 100 values. Increase the step or reduce its range.")
        return n
    }
    func values() throws -> [Double] {
        try (0..<count()).map { Swift.min(max,min+Double($0)*step) }
    }
    func includes(_ n: Double) -> Bool {
        n>=min-1e-10 && n<=max+1e-10 && abs((n-min)/step - ((n-min)/step).rounded()) < 1e-7
    }
}

struct SearchSpec: Codable, Equatable, Sendable {
    var width = SweepAxis(min:0.012,max:0.04,step:0.002)
    var height = SweepAxis(min:0.010,max:0.024,step:0.001)
    var wall = SweepAxis(min:0.0015,max:0.004,step:0.0005)
    var profile: Profile?
    var maxDisplacement = 0.001
    var maxStress = 12e6
    var maxMass = 0.090
    var minStiffness = 0.0 // N/m, point at the specified station

    var materials: [Material]?
    var profiles: [Profile] { profile.map { [$0] } ?? Profile.allCases }
    func validate() throws {
        let widths = try width.count(), heights = try height.count(), walls = try wall.count()
        if let materials {
            try require((1...6).contains(materials.count) && Set(materials).count == materials.count,"Choose up to six distinct sweep materials.")
            for material in materials { try material.validate() }
        }
        let total = (materials?.count ?? 1)*widths*heights*profiles.reduce(0) { $0 + ($1 == .solid ? 1 : walls) }
        try require(total <= 15_000,"The grid exceeds 15,000 designs. Increase an increment or limit sections.")
        try require((1e-9...100).contains(maxDisplacement) && (1...1e12).contains(maxStress) &&
                    (1e-9...1e6).contains(maxMass) && (0...1e15).contains(minStiffness),
                    "Use positive mass, deflection and stress limits and a nonnegative point stiffness.")
    }
    func failures(_ b: BeamSolution) -> [String] {
        var why = [String]()
        if b.mass > maxMass*(1+1e-10) { why.append("Mass") }
        if b.peakDisplacement > maxDisplacement*(1+1e-10) { why.append("Deflection") }
        if b.peakStress > min(maxStress,b.input.material.limit)*(1+1e-10) { why.append("Stress") }
        if minStiffness > 0 && (b.stiffness ?? 0) < minStiffness*(1-1e-10) { why.append("Stiffness") }
        if b.span < 10*b.input.size.height - 1e-12 { why.append("L/h") }
        if b.peakDisplacement > b.span*0.05 { why.append("Small motion") }
        if b.peakStrain > 0.002*(1+1e-10) { why.append("Linear strain") }
        return why
    }
}

struct Candidate: Identifiable, Equatable, Sendable {
    let id: Int
    let beam: BeamSolution
    let failures: [String]
    var mass: Double { beam.mass }
    var deflection: Double { beam.peakDisplacement }
    var feasible: Bool { failures.isEmpty }
}

struct Sweep: Sendable {
    let input: BeamInput
    let spec: SearchSpec
    let candidates: [Candidate]
    let invalidInputs: [BeamInput]
    var invalid: Int { invalidInputs.count }
    let frontier: [Int]
    let feasibleCount: Int
    var best: Candidate? { frontier.first.map { candidates[$0] } }

    init(_ input: BeamInput, _ spec: SearchSpec) throws {
        try spec.validate()
        let original = try BeamSolution(input)
        try require(original.peakMoment > 0,"No bending in this load case. Add a load away from the supports before searching.")
        try require(spec.minStiffness == 0 || original.stiffness != nil, "Move the point station away from a support to specify its stiffness.")
        self.input = input
        self.spec = spec
        var found = [Candidate]()
        var rejected = [BeamInput]()
        let widths = try spec.width.values(), heights = try spec.height.values(), walls = try spec.wall.values()
        for material in spec.materials ?? [input.material] {
            for profile in spec.profiles {
                for w in widths {
                    try Task.checkCancellation()
                    for h in heights {
                        for t in profile == .solid ? [input.size.wall] : walls {
                            var option = input
                            option.material = material
                            option.size.profile = profile
                            option.size.width = w
                            option.size.height = h
                            option.size.wall = t
                            do { try option.size.validate(.beam) }
                            catch { rejected.append(option); continue }
                            let beam = try BeamSolution(option)
                            let failures = spec.failures(beam)
                            found.append(Candidate(id:found.count,beam:beam,failures:failures))
                        }
                    }
                }
            }
        }
        try require(!found.isEmpty, "No valid cross sections. Reduce the wall or increase the outer dimensions.")
        candidates = found
        invalidInputs = rejected
        frontier = Self.pareto(found)
        feasibleCount = found.filter(\.feasible).count
    }

    /// Two objectives, both minimized. Resolve indistinguishable masses by displacement then grid order.
    static func pareto(_ candidates: [Candidate]) -> [Int] {
        let ordered = candidates.filter(\.feasible).sorted { a,b in
            let lhs = (a.mass*1e12).rounded(), rhs = (b.mass*1e12).rounded()
            if lhs != rhs { return lhs < rhs }
            if a.deflection != b.deflection { return a.deflection < b.deflection }
            return a.id < b.id
        }
        var best = Double.infinity
        var retained = [Int]()
        for c in ordered where c.deflection < best*(1-1e-12) {
            best = c.deflection
            retained.append(c.id)
        }
        return retained
    }
}

struct Sensitivity: Identifiable, Sendable {
    let parameter: String
    let displacement, mass, stress: Double
    var id: String { parameter }

    /// Central logarithmic derivative. Unitless response per fractional input change.
    static func table(_ b: BeamSolution) -> [Self] {
        guard b.peakDisplacement>0 && b.peakStress>0 else { return [] }
        var rows = [Self]()
        func test(_ name: String, _ change:(inout BeamInput,Double) -> Void) {
            var plus = b.input, minus = b.input
            change(&plus,1.01)
            change(&minus,0.99)
            guard let p = try? BeamSolution(plus), let m = try? BeamSolution(minus) else { return }
            let scale = log(1.01/0.99)
            func ratio(_ u: Double,_ v: Double) -> Double { log(u/v)/scale }
            rows.append(Self(parameter:name,displacement:ratio(p.peakDisplacement,m.peakDisplacement),
                             mass:ratio(p.mass,m.mass),stress:ratio(p.peakStress,m.peakStress)))
        }
        test("Width") { $0.size.width *= $1 }
        test("Height") { $0.size.height *= $1 }
        if b.input.size.profile != .solid { test("Wall") { $0.size.wall *= $1 } }
        test("Span") { $0.size.length *= $1 }
        test("Modulus") { $0.material.modulus *= $1 }
        test("Density") { $0.material.density *= $1 }
        return rows.filter { $0.mass.isFinite && $0.displacement.isFinite && $0.stress.isFinite }
    }
}

extension BeamSolution {
    /// Force at first assumed outer-fibre stress limit, normalized by gravitational weight.
    var strengthPerWeight: Double? { maxLoad.map { $0/(9.80665*mass) } }
    var stiffnessPerWeight: Double? { stiffness.map { $0/(9.80665*mass) } }
}

enum Challenge: String, Codable, CaseIterable, Identifiable, Sendable {
    case light = "Light span", arm = "Loaded arm"
    var id: Self { self }
    var input: BeamInput {
        let size = Dimensions(length:self == .light ? 0.240 : 0.180,width:0.03,height:0.016,wall:0.002,profile:.solid)
        return BeamInput(size:size,material:self == .light ? .pla : .coupon,load:BeamCase(force:self == .light ? 10 : 32))
    }
    var spec: SearchSpec {
        var s = SearchSpec()
        if self == .arm {
            s.height.max = 0.018
            s.maxDisplacement = 0.0025
            s.maxStress = 5e6
            s.maxMass = 0.07
        }
        return s
    }
    func eligible(_ b: BeamInput) -> Bool {
        let target = input
        let d = b.size
        return abs(d.length-target.size.length) <= 1e-10 && b.material == target.material && b.load == target.load &&
            spec.width.includes(d.width) && spec.height.includes(d.height) && (d.profile == .solid || spec.wall.includes(d.wall))
    }
    func score(_ b: BeamSolution, sweep: Sweep) -> Double {
        guard sweep.input == input && sweep.spec == spec, eligible(b.input), spec.failures(b).isEmpty,
              let lightest = sweep.best else { return 0 }
        return min(100,100*lightest.mass/b.mass)
    }
}

struct Variant: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var input: BeamInput
    var challenge: Challenge?
    func validate() throws {
        try validateText(name,"Variant name")
        try input.validate()
        if let challenge {
            let result = try BeamSolution(input)
            try require(challenge.eligible(input) && challenge.spec.failures(result).isEmpty,
                        "A challenge entry must meet the declared material, load and geometry limits.")
        }
    }
}
