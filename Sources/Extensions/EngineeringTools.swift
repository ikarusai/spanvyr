import Foundation
import simd

/// Trusted, compiled-in, read-only extensions. No executable path or code is loaded from a project.
struct ToolInput: Sendable {
    let inventory: Inventory
    let study: Study
}
struct ToolField: Equatable, Sendable {
    let name, value: String
    init(_ name:String,_ value:String) { self.name = name; self.value = value }
}
struct ToolOutput: Equatable, Sendable {
    let fields: [ToolField]
    let explanation: String
}
protocol EngineeringTool: Sendable {
    var key:String { get }
    var title:String { get }
    func evaluate(_ input:ToolInput) throws -> ToolOutput
}

struct ToolRegistry: Sendable {
    let tools: [any EngineeringTool]
    static let standard = Self(tools:[EnergyTool(),StockTool()])

    func result(_ key:String, input:ToolInput) throws -> ToolOutput {
        let targets = tools.filter { $0.key == key }
        guard targets.count == 1, let tool = targets.first else { throw StudioError("Missing or ambiguous engineering tool.") }
        return try tool.evaluate(input)
    }
}

struct StockTool: EngineeringTool {
    let key = "material-breakdown"
    let title = "Mass by material"
    struct Stock: Equatable, Sendable {
        let material:Material
        var pieces:Int
        var mass:Double
    }
    func group(_ inventory:Inventory) -> [Stock] {
        var groups = [Material:Int](), ordered = [Stock]()
        for line in inventory.lines {
            let material = line.part.material
            if let j = groups[material] {
                ordered[j].pieces += line.count
                ordered[j].mass += line.mass
            } else {
                groups[material] = ordered.count
                ordered.append(Stock(material:material,pieces:line.count,mass:line.mass))
            }
        }
        return ordered.sorted { $0.mass > $1.mass }
    }
    func evaluate(_ input:ToolInput) throws -> ToolOutput {
        let total = input.inventory.mass
        try require(total>0,"Add components to calculate material shares.")
        let fields = group(input.inventory).enumerated().map { index,entry in
            let label = "\(index+1)   "+entry.material.name+"  × \(entry.pieces)"
            return ToolField(label,massLabel(entry.mass)+"  /  "+number(100*entry.mass/total,places:2)+"%")
        }
        return ToolOutput(fields:fields,explanation:"Shares use the full material definition, including density, modulus, Poisson ratio and stress limit. Masses include production copies and exclude Boolean tools.")
    }
}

struct EnergyTool: EngineeringTool {
    let key = "strain-energy"
    let title = "Energy balance"

    struct Balance: Equatable, Sendable {
        let stored, applied:Double // J
        var difference:Double { abs(stored-applied) }
        var relative:Double {
            let reference = max(abs(stored),abs(applied))
            return reference>0 ? difference/reference : 0
        }
    }

    /// Gauss-Legendre on a single smooth segment. Both M² and displacement are at most quartic.
    static func gaussian(_ a:Double,_ b:Double,_ f:(Double)->Double) -> Double {
        guard a < b else { return 0 }
        let mid = (a+b)*0.5, half = (b-a)*0.5
        let offset = half*sqrt(3.0/5.0)
        return half*(5*(f(mid-offset)+f(mid+offset))+8*f(mid))/9
    }

    func balance(_ study:Study) throws -> Balance {
        switch study {
        case .none(let reason): throw StudioError(reason)
        case .beam(let b):
            func integral(_ f:(Double)->Double) -> Double {
                Self.gaussian(0,b.a,f)+Self.gaussian(b.a,b.span,f)
            }
            let strain = integral { x in
                let m = b.at(x).moment
                return (m*m)/(2*b.ei)
            }
            let point = b.load.force*b.at(b.a).displacement
            let line = b.load.distributed*integral { b.at($0).displacement }
            let couple = b.load.couple*b.at(b.span).slope
            return Balance(stored:strain,applied:0.5*(point+line+couple))
        case .truss(let t):
            let internalWork = t.members.reduce(0.0) { $0 + $1.force*$1.extensionM }
            let loadWork = t.truss.nodes.indices.reduce(0.0) { $0+simd_dot(t.truss.nodes[$1].load,t.displacements[$1]) }
            return Balance(stored:0.5*internalWork,applied:0.5*loadWork)
        }
    }

    func evaluate(_ input:ToolInput) throws -> ToolOutput {
        let b = try balance(input.study)
        try require(b.stored.isFinite && b.applied.isFinite,"The energy check exceeds the numeric range.")
        let status = b.relative < 1e-7 ? "Consistent" : "Review the load case"
        let fields = [ToolField("Strain energy",magnitude(b.stored,places:6)+" J"),
                      ToolField("Work of applied loads",magnitude(b.applied,places:6)+" J"),
                      ToolField("Absolute difference",magnitude(b.difference,places:6)+" J"),
                      ToolField("Balance",status)]
        let formula: String
        if case .beam = input.study { formula = "Beam bending integrates M² / (2 E I) on each side of the point force." }
        else { formula = "Axial energy sums half of each bar’s force times its extension." }
        return ToolOutput(fields:fields,explanation:formula+" Load work assumes a proportional ramp from zero in the linear model. Matching energy checks internal consistency only.")
    }
}

extension OutputSnapshot {
    var toolInput:ToolInput { ToolInput(inventory:inventory,study:study) }
}
