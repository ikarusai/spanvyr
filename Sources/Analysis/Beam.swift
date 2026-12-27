import Foundation

enum Supports: String, Identifiable, Codable, CaseIterable, Sendable {
    case cantilever, simple
    var id: Self { self }
    var label: String { self == .cantilever ? "Fixed end" : "Pin + roller" }
}

/// Positive force and distributed load act down (−local Y). Positive applied end couple rotates clockwise.
struct BeamCase: Codable, Equatable, Sendable {
    var support = Supports.cantilever
    var force = 10.0             // N
    var fraction = 1.0           // x / length
    var distributed = 0.0        // N/m over the full span
    var couple = 0.0             // N·m at x = length

    func validate() throws {
        try require((-1e6...1e6).contains(force), "Point force must be within ±1,000,000 N.")
        try require((0...1).contains(fraction), "Position the force between 0% and 100% of the span.")
        try require((-1e6...1e6).contains(distributed), "Line load must be within ±1,000,000 N/m.")
        try require((-1e6...1e6).contains(couple), "End moment must be within ±1,000,000 N·m.")
    }
    var tipOnly: Bool { support == .cantilever && fraction == 1 && distributed == 0 && couple == 0 }
    var unloaded: Bool { force == 0 && distributed == 0 && couple == 0 }
}

struct BeamInput: Codable, Equatable, Sendable {
    var size: Dimensions
    var material: Material
    var load: BeamCase
    init(size: Dimensions, material: Material, load: BeamCase = BeamCase()) {
        self.size = size
        self.material = material
        self.load = load
    }
    init(_ p: Part) throws {
        try require(p.canStudyBeam, "Select a straight, unmodified beam. Features that vary its cross section must be suppressed for this study.")
        self.init(size:p.size,material:p.material,load:p.load ?? BeamCase())
    }
    func validate() throws {
        try size.validate(.beam)
        try material.validate()
        try load.validate()
        try require(size.section.inertia > 0 && size.section.area > 0, "The section has no usable area or inertia.")
    }
}

struct BeamStation: Equatable, Sendable {
    let x: Double
    let displacement: Double    // m down
    let slope: Double           // positive down
    let moment: Double          // N·m, positive if top is in tension
    let shear: Double           // N, equals −dM/dx
    let stress: Double          // Pa, signed at top
    let strain: Double          // top fibre
}

/// Superposed Euler–Bernoulli solution and analytical critical stations.
/// Boundary data are applied before evaluating samples. Peaks are independent of plot sampling.
struct BeamSolution: Equatable, Sendable {
    let input: BeamInput
    let span, a, ei, mass: Double
    let leftReaction, rightReaction, rootMoment, initialSlope: Double
    private(set) var bendLocation = 0.0
    private(set) var momentLocation = 0.0
    var load: BeamCase { input.load }
    var section: Section { input.size.section }
    var peakDisplacement: Double { abs(at(bendLocation).displacement) }
    var peakMoment: Double { abs(at(momentLocation).moment) }
    var peakStress: Double { abs(at(momentLocation).stress) }
    var peakStrain: Double { peakStress / input.material.modulus }
    var peakShear: Double {
        [at(0).shear,at(a,left:true).shear,at(a).shear,at(span).shear].map(abs).max() ?? 0
    }
    var tip: Double { at(span).displacement }
    var tipStiffness: Double { 3*ei/(span*span*span) }
    var unitPointCompliance: Double {
        if load.support == .cantilever { return a*a*a/(3*ei) }
        let b = span-a
        return a*a*b*b/(3*ei*span)
    }
    private func finiteRatio(_ numerator:Double, _ denominator:Double) -> Double? {
        guard denominator > 0 else { return nil }
        let ratio = numerator/denominator
        return ratio.isFinite ? ratio : nil
    }
    var stiffness: Double? { finiteRatio(1,unitPointCompliance) }
    var strengthFactor: Double? { finiteRatio(input.material.limit,peakStress) }
    var maxLoad: Double? {
        guard load.distributed == 0, load.couple == 0 else { return nil }
        let arm = load.support == .cantilever ? a : a*(span-a)/span
        return finiteRatio(input.material.limit * section.inertia * 2,arm * input.size.height)
    }
    var warnings: [String] {
        var issues = [String]()
        if span < 10*input.size.height - 1e-12 { issues.append("L/h < 10. Shear deformation may matter.") }
        if peakDisplacement > 0.05*span { issues.append("Motion exceeds 5% of span. Small-deflection theory may be inaccurate.") }
        if peakStrain > 0.002 { issues.append("Peak strain exceeds 0.2%. Check the linear material range.") }
        if peakStress > input.material.limit { issues.append("The assumed stress limit is exceeded.") }
        if load.support == .simple && min(leftReaction,rightReaction) < -max(abs(leftReaction),abs(rightReaction))*1e-12 {
            issues.append("A negative support reaction requires hold-down. Separation from the support is outside this model.")
        }
        if load.force != 0 && (a == 0 || a == span && load.support == .simple) {
            issues.append("The point force acts directly at a support. It causes no bending.")
        }
        return issues
    }

    init(_ input: BeamInput) throws {
        try input.validate()
        self.input = input
        let l = input.size.length, loads = input.load
        let f = loads.force, q = loads.distributed, m = loads.couple
        let pos = l*loads.fraction
        self.span = l
        self.a = pos
        self.mass = l*input.size.section.area*input.material.density
        self.ei = input.material.modulus*input.size.section.inertia
        if loads.support == .cantilever {
            leftReaction = f + q*l
            rightReaction = 0
            rootMoment = f*pos + q*l*l/2 + m
            initialSlope = 0
        } else {
            let b = l-pos
            leftReaction = f*(b/l) + q*l/2 - m/l
            rightReaction = f*(pos/l) + q*l/2 + m/l
            rootMoment = 0
            initialSlope = (f*b*pos*(l+b)/(6*l) + q*l*l*l/24 - m*l/6)/ei
        }
        try require([mass,ei].allSatisfy { $0.isFinite && $0>0 } && [leftReaction,rightReaction,rootMoment,initialSlope].allSatisfy(\.isFinite),
                    "Load case is outside the finite range of this model.")
        findExtrema()
        try require([peakDisplacement,peakMoment,peakStress,peakStrain,peakShear].allSatisfy(\.isFinite),
                    "The beam response is outside the calculation range.")
    }

    func at(_ position: Double, left: Bool = false) -> BeamStation {
        let x = position.clamped(0,span), l = span
        let f = load.force, q = load.distributed, c = load.couple
        let s = l-x, b = l-a
        let active = x < a || ((left || x == l) && x == a && x > 0)
        let moment, shear, slope, displacement:Double

        // Superpose each load in factored form. In particular, an almost-supported load
        // must never be recovered by subtracting two full-span displacement polynomials.
        if load.support == .cantilever {
            let u = min(a,x), v = max(a,x)
            moment = f*max(0,a-x) + q*s*s/2 + c
            shear = (active ? f : 0) + q*s
            let point = f*u*u*(3*v-u)/6
            let line = q*x*x*(6*l*l - 4*l*x + x*x)/24
            displacement = (point + line + c*x*x/2)/ei
            slope = (f*u*(2*a-u)/2 + q*x*(3*l*s+x*x)/6 + c*x)/ei
        } else {
            // Measure x from the support on its side of the point load. Reflect the
            // right-hand piece of the point-force solution, including the slope sign.
            let leading = x <= a
            let u = leading ? x : s
            let v = leading ? b : a
            let d = leading ? a : b
            let core = (d-u)*(d+u) + 2*a*b
            let coefficient = f*(v/l)/6
            moment = -f*(min(x,a)/l)*min(s,b) - q*x*s/2 + c*(x/l)
            shear = (active ? f*(b/l) : -f*(a/l)) + q*(s-x)/2 - c/l
            let point = coefficient*u*core
            let line = q*x*s*(l*l + x*s)/24
            displacement = (point + line - c*x*s*(l+x)/(6*l))/ei
            let rotation = (leading ? 1.0 : -1.0)*coefficient*(core-2*u*u)
            slope = (rotation + q*(s-x)*(l*l+2*x*s)/24 + c*(3*x*x-l*l)/(6*l))/ei
        }
        let stress = moment * input.size.height/(2*section.inertia)
        return BeamStation(x:x, displacement:displacement,slope:slope,moment:moment,shear:shear,
                           stress:stress,strain:stress/input.material.modulus)
    }

    func samples(_ divisions: Int = 100, jumps: Bool = false) -> [BeamStation] {
        let n = divisions.clamped(2,2000)
        // Preserve the exact span ends and the load, even if the two are very close.
        let landmarks = Set([0.0,span,a,bendLocation,momentLocation])
        var xs = Array(landmarks)
        for k in 1..<n {
            let station = span * Double(k)/Double(n)
            if !landmarks.contains(where:{ abs($0-station)<span*1e-12 }) { xs.append(station) }
        }
        var values = [BeamStation]()
        for x in xs.sorted() {
            if jumps && a == x && a > 0 && a < span && load.force != 0 { values.append(at(x,left:true)) }
            values.append(at(x))
        }
        return values
    }

    private mutating func findExtrema() {
        var momentCandidates = [0.0, a, span]
        var bendCandidates = momentCandidates
        for (start,end) in [(0.0,a),(a,span)] where end>start {
            let q = load.distributed, length = end-start
            let edge = at(start)
            if q != 0 {
                let critical = start + edge.shear/q
                if critical > start && critical < end { momentCandidates.append(critical) }
            }
            // Roots of M partition slope into monotone intervals. A slope zero is a candidate bend peak.
            let roots = realRoots(q*length*length/2,-edge.shear*length,edge.moment)
                .map { start + $0*length }.filter { $0>start && $0<end }.sorted()
            let breaks = [start] + roots + [end]
            bendCandidates += roots
            for index in 1..<breaks.count {
                var lo = breaks[index-1], hi = breaks[index]
                let left = at(lo).slope, right = at(hi).slope
                guard left != 0, right != 0, left.sign != right.sign else { continue }
                for _ in 0..<56 {
                    let middle = (lo+hi)/2
                    if (at(middle).slope >= 0) == (left >= 0) { lo = middle } else { hi = middle }
                }
                bendCandidates.append((lo+hi)/2)
            }
        }
        for p in momentCandidates where abs(at(p).moment) > abs(at(momentLocation).moment) { momentLocation = p }
        for p in bendCandidates where abs(at(p).displacement) > abs(at(bendLocation).displacement) { bendLocation = p }
    }
}

/// Cancellation-resistant candidates in the dimensionless interval 0...1.
func realRoots(_ a: Double, _ b: Double, _ c: Double) -> [Double] {
    let scale = max(abs(a),abs(b),abs(c))
    guard scale > 0 && scale.isFinite else { return [] }
    let x = a/scale, y = b/scale, z = c/scale
    let result: [Double]
    if x == 0 { result = y == 0 ? [] : [-z/y] }
    else {
        let d = y*y - 4*x*z
        if d < 0 { return [] }
        if d == 0 { result = [-y/(2*x)] }
        else {
            let q = -0.5 * (y + (y >= 0 ? sqrt(d) : -sqrt(d)))
            result = [q/x,z/q]
        }
    }
    return result.filter { $0.isFinite && $0 >= 0 && $0 <= 1 }
}
