import Foundation
import CryptoKit
import simd

enum MetricID: String, Codable, CaseIterable, Sendable {
    case length, width, height, mass, deflection, clearance, holeDiameter, holeU, holeV
    case assemblyX, assemblyY, assemblyZ
    case caseTravel, caseStress
    var worldAxis: Axis? {
        switch self {
        case .assemblyX: .x
        case .assemblyY: .y
        case .assemblyZ: .z
        default: nil
        }
    }
    var unit: String { self == .mass ? "g" : self == .caseStress ? "MPa" : "mm" }
    var relation: String {
        switch self {
        case .clearance: "≥"
        case .holeDiameter,.holeU,.holeV: "="
        default: "≤"
        }
    }
    var method: String {
        switch self {
        case .assemblyX,.assemblyY,.assemblyZ: "World extent of all production primitives · analytic axis projections"
        case .mass: "Analytic volume × nominal density · one instance"
        case .deflection: "Euler–Bernoulli 0.3 · absolute peak, uniform section, prescribed loads"
        case .caseStress,.caseTravel: "Euler–Bernoulli 0.3 · worst absolute analytical peak across primary and factored cases"
        case .clearance: "Axis-aligned boxes · Euclidean gap, positive shared volume always fails"
        case .holeDiameter,.holeU,.holeV: "OCCT regenerated through-hole · local cutter dimensions and offsets"
        default: "Local primitive envelope · X length, Y height, Z width"
        }
    }
}

struct Requirement: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var part: UUID
    var metric: MetricID
    var expected: Double
    var tolerance = 0.0
    var other: UUID?
    var feature: UUID?
    var axis: Axis?
    func validate() throws {
        try validateText(id,"Test name")
        try require(abs(expected) <= 1e12 && (0...1e12).contains(tolerance),"Invalid expectation or tolerance.")
        try require(expected >= 0 || metric == .holeU || metric == .holeV,"Use a nonnegative limit.")
        let hole = [.holeU,.holeV,.holeDiameter].contains(metric)
        try require((hole && feature != nil && axis != nil) || (!hole && feature == nil && axis == nil),"Only hole tests take a feature and axis.")
        try require((metric == .clearance) == (other != nil) && other != part,"Clearance needs two distinct components.")
    }
    func measure(_ scene: Scene) throws -> Double {
        func production(_ key: UUID) throws -> Body {
            guard let b = scene.body(key), !scene.tools.contains(key) else { throw StudioError("Missing component or construction tool.") }
            return b
        }
        if let axis = metric.worldAxis { return try scene.assemblySpan(axis)*1000 }
        let b = try production(part), p = b.part, s = p.size
        switch metric {
        case .assemblyX,.assemblyY,.assemblyZ: throw StudioError("Missing projection axis.")
        case .mass:
            try require(!p.requiresKernel && p.kind != .sketch && p.kind != .truss,"Mass checks require an analytic primitive or uniform beam.")
            return b.mass*1000
        case .deflection:
            let beam = try BeamSolution(BeamInput(p))
            try require(beam.warnings.isEmpty,beam.warnings.joined(separator:" "))
            return beam.peakDisplacement*1000
        case .caseTravel,.caseStress:
            let envelope = try LoadEnvelope(p)
            try require(!p.scenarios.isEmpty,"Add a named load case before testing the envelope.")
            try require(envelope.warnings.isEmpty,envelope.warnings.joined(separator:" "))
            return envelope.peak(metric == .caseStress ? .stress : .displacement).value
        case .length,.width,.height:
            try require(!p.requiresKernel && p.kind != .sketch && p.kind != .truss,"Only unmodified primitive envelopes are supported.")
            if p.kind.rectangular { return 1000 * (metric == .length ? s.length : metric == .width ? s.width : s.height) }
            return 1000 * (metric == .height && p.kind != .sphere ? s.height : 2*s.radius)
        case .clearance:
            guard let other else { throw StudioError("Select a second box.") }
            let second = try production(other)
            for body in [b,second] {
                let item = body.part
                try require(item.pattern == nil && !item.requiresKernel && item.kind.rectangular &&
                    (item.kind != .beam || item.size.profile == .solid) && body.frame.basis == matrix_identity_double3x3,
                    "Clearance needs two unrotated, unpatterned solid boxes.")
            }
            return 1000 * boxGap(b.bounds.low,b.bounds.high,second.bounds.low,second.bounds.high)
        case .holeDiameter,.holeU,.holeV:
            guard [.plate,.block].contains(p.kind), scene.cache?.shapes[p.id] != nil,
                  let f = p.activeFeatures.first(where: { $0.id == feature && $0.kind == .hole && $0.axis == axis }) else {
                throw StudioError("No matching regenerated hole on this axis.")
            }
            let half = V3(s.length,s.height,s.width)/2
            let indices = [0,1,2].filter { $0 != f.axis.index }
            let edge = V2(half[indices[0]]-abs(f.offset.x),half[indices[1]]-abs(f.offset.y))
            var inset = 0.0
            for op in p.activeFeatures where op.id != f.id {
                if op.kind == .hole && op.axis == f.axis {
                    try require((op.offset-f.offset).norm > op.amount+f.amount,"Overlapping or tangent bores.")
                } else if op.kind == .fillet && !op.allEdges && op.axis == f.axis && inset == 0 && p.activeFeatures.first?.id == op.id {
                    inset = op.amount
                } else { throw StudioError("Intersecting operations cannot be ruled out.") }
            }
            // Signed distance to the rounded rectangle, measured from its straight-edge core.
            let q = V2(repeating:inset)-edge
            let margin = inset-simd_max(q,.zero).norm-min(max(q.x,q.y),0)
            try require(margin > f.amount,"Bore may break through an outside edge.")
            return 1000 * (metric == .holeDiameter ? 2*f.amount : metric == .holeU ? f.offset.x : f.offset.y)
        }
    }
}

func boxGap(_ lo: V3, _ hi: V3, _ otherLo: V3, _ otherHi: V3) -> Double {
    simd_max(.zero,simd_max(otherLo-hi,lo-otherHi)).norm
}

struct CheckResult: Codable, Sendable, Identifiable {
    var id: String { requirement.id }
    let requirement: Requirement
    let actual: Double?
    let status, unit, relation, method, explanation: String
    init(_ r: Requirement, _ scene: Scene) {
        requirement = r
        unit = r.metric.unit
        method = r.metric.method
        relation = r.metric.relation
        do {
            let value = try r.measure(scene)
            try require(value.isFinite,"No finite result.")
            actual = value
            if r.metric == .clearance, let a = scene.body(r.part), let b = scene.body(r.other) {
                func mm(_ body:Body) -> Bounds { Bounds(low:body.bounds.low*1000,high:body.bounds.high*1000) }
                if let common = BoxOverlap(mm(a),mm(b)) {
                    status = "FAIL"
                    explanation = "Shared volume "+magnitude(common.volume,places:5)+" mm³. Overlap fails even at a zero gap limit."
                    return
                }
            }
            let delta = value-r.expected
            let error = relation == "=" ? abs(delta) : relation == "≤" ? delta : -delta
            let ok = error <= r.tolerance
            status = ok ? "PASS" : "FAIL"
            var info = (ok ? "Within tolerance. Margin " : "Outside tolerance by ") + String(format:"%.6g",abs(r.tolerance-error)) + " " + unit
            if r.metric == .caseTravel || r.metric == .caseStress, let part = scene.body(r.part)?.part,
               let family = try? LoadEnvelope(part) {
                let peak = family.peak(r.metric == .caseTravel ? .displacement : .stress)
                info += " · "+peak.name+" at "+number(peak.x_mm)+" mm"
            }
            explanation = info
        } catch {
            status = "UNSUPPORTED"
            actual = nil
            explanation = error.localizedDescription
        }
    }
    func encode(to encoder: Encoder) throws {
        var box = encoder.container(keyedBy:CodingKeys.self)
        try box.encode(requirement,forKey:.requirement)
        try box.encode(actual,forKey:.actual)
        try box.encode(status,forKey:.status)
        try box.encode(unit,forKey:.unit)
        try box.encode(relation,forKey:.relation)
        try box.encode(method,forKey:.method)
        try box.encode(explanation,forKey:.explanation)
    }
    var comparison: String {
        (actual.map { String(format:"%.8g",$0) } ?? "—") + " " + relation + " " + String(requirement.expected) + " " + unit + "   ± " + String(requirement.tolerance)
    }
}

extension Project {
    var revision: String {
        get throws { try SHA256.hash(data:ProjectFile.data(self)).map { String(format:"%02x",$0) }.joined() }
    }
}

struct Verification: Encodable, Sendable {
    let version = "IKARUS SPANVYR 0.5 / Studio mechanics 0.3"
    let revision: String
    let defaultBeamLoad = BeamCase()
    let inputs: Project
    let results: [CheckResult]
    let status: String
    let scope = "Nominal geometry and materials. Linear static bending excludes contact and self-weight. No certification."
    // Retain scene references for the readable placement table. JSON already carries the complete project.
    private let production: [Body]
    private enum CodingKeys: String, CodingKey { case version, revision, defaultBeamLoad, inputs, results, status, scope }
    init(_ project: Project, _ scene: Scene) throws {
        production = scene.production
        revision = try project.revision
        inputs = project
        results = (project.requirements ?? []).map { CheckResult($0,scene) }
        status = results.contains { $0.status == "FAIL" } ? "FAIL" :
            results.isEmpty || results.contains { $0.status == "UNSUPPORTED" } ? "UNSUPPORTED" : "PASS"
    }
    var markdown: String {
        func plain(_ s:String) -> String {
            s.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || " .-".unicodeScalars.contains($0) ? String($0) : "&#\($0.value);" }.joined()
        }
        func label(_ n:Double) -> String { String(format:"%.12g",n) }
        func mm(_ n:Double) -> String { label(n*1000) }
        func target(_ id:UUID) -> String {
            guard let p = inputs.part(id) else { return "Missing component " + id.uuidString }
            return plain(p.name)+" ("+id.uuidString+")"
        }
        var lines = ["# \(plain(inputs.title)) · \(status)",version,"Revision `\(revision)`",scope]
        guard !results.isEmpty else { return (lines+["No requirements defined."]).joined(separator:"\n\n")+"\n" }
        var table = ["| Requirement | Result | Actual | Expected | Tolerance | Unit |",
                     "|---|---|---:|---:|---:|---|"]
        for row in results {
            let r = row.requirement
            table.append("| \(plain(r.id)) | \(row.status) | \(row.actual.map(label) ?? "—") | \(row.relation) \(label(r.expected)) | \(label(r.tolerance)) | \(row.unit) |")
        }
        lines.append(table.joined(separator:"\n"))
        lines.append("The absolute tolerance relaxes each bound in its test direction. Margins include that allowance.")
        var related = Set<UUID>()
        let assembly = results.contains { $0.requirement.metric.worldAxis != nil }
        var placed = Set<UUID>()
        for row in results {
            let r = row.requirement
            lines.append("## \(row.status) · \(plain(row.id))")
            let reference: String
            if let axis = r.metric.worldAxis {
                reference = "Production assembly · world " + axis.rawValue
            } else {
                related.insert(r.part)
                if let other = r.other {
                    related.insert(other)
                    placed.formUnion([r.part,other])
                    reference = target(r.part)+" and "+target(other)
                } else { reference = target(r.part) }
            }
            lines.append("\(r.metric.rawValue) · \(reference)")
            if let feature = r.feature, let axis = r.axis {
                lines.append("Required hole \(feature) · axis \(axis.rawValue)")
            }
            lines.append(row.method+". "+plain(row.explanation))
        }
        lines.append("## Model inputs")
        if let book = inputs.parameters, let values = try? book.values() {
            var rows = ["| Project parameter | Expression | Value |","|---|---|---:|"]
            for v in book.variables {
                rows.append("| \(plain(v.name)) | \(plain(v.expression)) | \(values[v.name].map(label) ?? "—") |")
            }
            if rows.count > 2 { lines.append(rows.joined(separator:"\n")) }
            if !book.links.isEmpty {
                var links = ["| Component | Field | Expression | mm |","|---|---|---|---:|"]
                for link in book.links {
                    let value = inputs.part(link.part).map { mm($0[keyPath:link.field.path]) } ?? "—"
                    links.append("| \(target(link.part)) | \(link.field.title) | \(plain(link.expression)) | \(value) |")
                }
                lines.append(links.joined(separator:"\n"))
            }
        }
        if assembly || !placed.isEmpty {
            var rows = ["| Production instance | Origin XYZ (mm) | X range (mm) | Y range (mm) | Z range (mm) |",
                        "|---|---|---|---|---|"]
            for body in production where assembly || placed.contains(body.part.id) {
                related.insert(body.part.id)
                let origin = body.frame.origin
                let center = [origin.x,origin.y,origin.z].map(mm).joined(separator:", ")
                let extent = [Axis.x,.y,.z].map { axis -> String in
                    guard let range = try? body.interval(along:axis) else { return "Unavailable" }
                    return mm(range.lowerBound)+" to "+mm(range.upperBound)
                }
                rows.append("| \(target(body.part.id)) #\(body.instance+1) | \(center) | "+extent.joined(separator:" | ")+" |")
            }
            if rows.count > 2 { lines.append(rows.joined(separator:"\n")) }
        }
        for p in inputs.parts where related.contains(p.id) {
            let s = p.size
            lines.append("### "+target(p.id))
            let params = ParameterCode.fields(p).map { key,value in "`"+key+"` "+label(value) }
            var notes = [p.kind.rawValue,plain(p.material.name)]
            if p.kind == .beam { notes.append(s.profile.rawValue) }
            lines.append((notes+params).joined(separator:" · "))
            if p.kind == .beam {
                let l = p.load ?? BeamCase()
                lines.append("\(l.support.label) · \(label(l.force)) N at x/L = \(label(l.fraction)) · \(label(l.distributed)) N/m · \(label(l.couple)) N·m")
                for c in p.scenarios {
                    let q = c.load
                    lines.append("\(plain(c.name)) · factor \(label(c.factor)) × [\(q.support.label) · \(label(q.force)) N at x/L = \(label(q.fraction)) · \(label(q.distributed)) N/m · \(label(q.couple)) N·m]")
                }
                if p.canStudyBeam {
                    var description = "Area \(label(s.section.area*1e6)) mm² · I \(label(s.section.inertia*1e12)) mm⁴"
                    if l.tipOnly { description += " · peak travel |P|L³ / (3EI)" }
                    lines.append(description)
                }
            }
            for feature in p.stack {
                var description = "\(feature.kind.label) \(feature.id) · \(feature.summary)"
                if feature.kind == .hole {
                    description += " · axis \(feature.axis.rawValue) · diameter \(mm(2*feature.amount)) mm · local U, V (\(mm(feature.offset.x)), \(mm(feature.offset.y))) mm"
                }
                lines.append(description)
            }
        }
        return lines.joined(separator:"\n\n")+"\n"
    }

}

func jsonBytes<T: Encodable>(_ value: T) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
    return try encoder.encode(value)
}
