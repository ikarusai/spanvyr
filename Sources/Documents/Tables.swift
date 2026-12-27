import Foundation

/// UTF-8, comma, CRLF. Only document strings pass through label(). Numeric fields stay numeric.
struct CSVTable {
    private let columns:Int
    private(set) var data:Data
    init(_ headings:[String]) {
        columns = headings.count
        data = Data((headings.joined(separator:",")+"\r\n").utf8)
    }

    static func label(_ input:String) -> String {
        let trimmed = input.trimmingCharacters(in:.whitespacesAndNewlines)
        let trigger = trimmed.first.map { "=+-@＝＋－＠".contains($0) } ?? false
        let escaped = input.replacingOccurrences(of:"\"",with:"\"\"")
        return "\"" + (trigger ? "'" : "") + escaped + "\""
    }

    mutating func row(_ values:[String]) throws {
        try require(values.count == columns,"Inconsistent export column count.")
        data.append(contentsOf:(values.joined(separator:",")+"\r\n").utf8)
    }
}

enum Tables {
    private static func s(_ n:Double?) -> String { n.map { String($0) } ?? "" }
    private static func text(_ t:String) -> String { CSVTable.label(t) }

    static func bill(_ inventory:Inventory) throws -> Data {
        try require(!inventory.lines.isEmpty,"The bill is empty.")
        var table = CSVTable(["source_id","group","component","type","copies","material","density_kg_m3","E_Pa","poisson",
                              "assumed_limit_Pa","unit_volume_m3","unit_surface_m2","unit_mass_kg","total_mass_kg","method"])
        for row in inventory.lines {
            let p = row.part, m = p.material
            try table.row([p.id.uuidString,text(p.group),text(p.name),p.kind.rawValue,String(row.count),text(m.name),
                           s(m.density),s(m.modulus),s(m.poisson),s(m.limit),s(row.properties.volume),
                           s(row.properties.surface),s(row.unitMass),s(row.mass),text(row.properties.source)])
        }
        return table.data
    }

    static let inputColumns = ["profile","span_m","width_m","height_m","wall_m","material","density_kg_m3","E_Pa",
                               "poisson","assumed_limit_Pa","support","downward_N","position_fraction","downward_N_m","clockwise_Nm"]

    static func fields(_ b:BeamInput) -> [String] {
        let d = b.size, m = b.material, l = b.load
        return [d.profile.rawValue,s(d.length),s(d.width),s(d.height),d.profile == .solid ? "" : s(d.wall),
                text(m.name),s(m.density),s(m.modulus),s(m.poisson),s(m.limit),
                l.support.rawValue,s(l.force),s(l.fraction),s(l.distributed),s(l.couple)]
    }

    static func study(_ model:Study) throws -> Data {
        switch model {
        case .none(let reason): throw StudioError(reason)
        case .beam(let b):
            let columns = ["x_m","point_side","deflection_down_m","slope_down_rad","moment_top_tension_Nm","shear_N",
                           "top_stress_Pa","top_strain","left_up_N","right_up_N","root_counterclockwise_Nm","I_m4","beam_mass_kg",
                           "screen_warnings"]
            var table = CSVTable(columns+inputColumns)
            let constant = [s(b.leftReaction),s(b.rightReaction),s(b.rootMoment),s(b.section.inertia),s(b.mass),
                            text(b.warnings.joined(separator:" | "))] + fields(b.input)
            let rows = b.samples(160,jumps:true)
            for (j,p) in rows.enumerated() {
                let side = j+1<rows.count && rows[j+1].x == p.x ? "left" : (j>0 && rows[j-1].x == p.x ? "right" : "")
                let point = [s(p.x),side,s(p.displacement),s(p.slope),s(p.moment),s(p.shear),s(p.stress),s(p.strain)]
                try table.row(point+constant)
            }
            return table.data
        case .truss(let t):
            var table = CSVTable(["kind","id","x_m","y_m","support","Fx_N","Fy_N","ux_m","uy_m","Rx_N","Ry_N",
                                  "from_node","to_node","length_m","extension_m","tension_N","stress_Pa","strain",
                                  "area_m2","E_Pa","density_kg_m3","assumed_limit_Pa","screen_warnings"])
            let constant = [s(t.area),s(t.material.modulus),s(t.material.density),s(t.material.limit),text(t.warnings.joined(separator:" | "))]
            for (k,n) in t.truss.nodes.enumerated() {
                let u = t.displacements[k], r = t.reactions[k]
                let joint = ["node",String(k+1),s(n.point.x),s(n.point.y),text(n.support.rawValue),s(n.load.x),s(n.load.y),
                             s(u.x),s(u.y),s(r.x),s(r.y)]
                try table.row(joint + Array(repeating:"",count:7) + constant)
            }
            for (k,b) in t.truss.bars.enumerated() {
                let member = t.members[k]
                let quantities = [String(b.a+1),String(b.b+1),s(member.length),s(member.extensionM),s(member.force),s(member.stress),s(member.strain)]
                let blank = ["member",String(k+1)] + Array(repeating:"",count:9)
                try table.row(blank + quantities + constant)
            }
            return table.data
        }
    }

    static func experiments(_ list:[Reading]) throws -> Data {
        try require(!list.isEmpty,"Record at least one trial before exporting the notebook.")
        let columns = ["id","source","label","specimen","x_m","raw_m","zero_m","gain","bound_m","calibrated_m",
                       "predicted_m","residual_m","absolute_percent_of_prediction","within_bound","screen_warnings"]
        var table = CSVTable(columns+inputColumns)
        for item in list {
            let row = try item.result()
            let d = row.difference, cal = item.instrument
            let trial = [item.id.uuidString,item.source.rawValue,text(item.name),text(item.specimen),s(row.location),
                         s(item.raw),s(cal.zero),s(cal.gain),s(cal.bound),s(d.calibrated),s(d.predicted),s(d.residual),s(d.percent),
                         String(d.compatible),text(row.beam.warnings.joined(separator:" | "))]
            try table.row(trial+fields(item.input))
        }
        return table.data
    }

    private static let outputColumns = ["mass_kg","abs_peak_m","abs_peak_Pa","point_stiffness_N_m","strength_weight","stiffness_weight_m_inv"]
    private static func results(_ b: BeamSolution) -> [String] {
        [s(b.mass),s(b.peakDisplacement),s(b.peakStress),s(b.stiffness),s(b.strengthPerWeight),s(b.stiffnessPerWeight)]
    }

    static func variants(_ variants:[Variant]) throws -> Data {
        try require(!variants.isEmpty,"Save a design before exporting variants.")
        var table = CSVTable(["id","name","challenge","screen_warnings"] + inputColumns + outputColumns)
        for v in variants {
            let b = try BeamSolution(v.input)
            let header = [v.id.uuidString,text(v.name),text(v.challenge?.rawValue ?? ""),text(b.warnings.joined(separator:" | "))]
            try table.row(header + fields(v.input) + results(b))
        }
        return table.data
    }

    static func sweep(_ sweep:Sweep) throws -> Data {
        let criteria = ["max_mass_kg","max_deflection_m","max_stress_Pa","min_k_N_m"]
        var table = CSVTable(["grid_id","feasible","pareto","lightest","failed_checks"] + inputColumns + outputColumns + criteria)
        let retained = Set(sweep.frontier), spec = sweep.spec
        let limits = [s(spec.maxMass),s(spec.maxDisplacement),s(spec.maxStress),s(spec.minStiffness)]
        for c in sweep.candidates {
            if c.id % 100 == 0 { try Task.checkCancellation() }
            let marks = [String(c.id+1),String(c.feasible),String(retained.contains(c.id)),
                         String(c.id == sweep.best?.id),text(c.failures.joined(separator:" | "))]
            try table.row(marks + fields(c.beam.input) + results(c.beam) + limits)
        }
        for (n,input) in sweep.invalidInputs.enumerated() {
            if n % 100 == 0 { try Task.checkCancellation() }
            let marks = [String(sweep.candidates.count+n+1),"false","false","false",text("Invalid section geometry")]
            let unavailable = Array(repeating:"",count:outputColumns.count)
            try table.row(marks + fields(input) + unavailable + limits)
        }
        return table.data
    }
}
