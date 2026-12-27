import Foundation
import simd

extension BeamSolution {
    /// Retain the exact load and include extrema between the regular mesh rings.
    /// Suppress redundant rows at the precision of the display buffers.
    var displaySections: [BeamStation] {
        var anchors = [0.0,span]
        if a > 0 && a < span && load.force != 0 { anchors.append(a) }
        func separated(_ x:Double) -> Bool { !anchors.contains { abs($0-x) <= 1e-7*span } }
        if separated(bendLocation) { anchors.append(bendLocation) }
        if separated(momentLocation) { anchors.append(momentLocation) }
        let grid = (1..<48).map { span * Double($0)/48 }.filter(separated)
        return (grid + anchors).sorted().map { at($0) }
    }
}

extension BeamStation {
    /// Shared by the surface, load symbols and probe marker.
    func position(span:Double, factor:Double, y:Double = 0, z:Double = 0) -> V3 {
        let angle = atan(slope * factor)
        return V3(x - span/2 + y*sin(angle),y*cos(angle) - factor*displacement,z)
    }
}

enum Field: String, CaseIterable, Identifiable, Sendable {
    case stress = "Stress", strain = "Strain", displacement = "Displacement", moment = "Moment", shear = "Shear", force = "Axial force"
    var id: Self { self }
    var unit: String {
        switch self {
        case .stress: "MPa"
        case .strain: "µε"
        case .displacement: "mm"
        case .moment: "N·m"
        case .shear,.force: "N"
        }
    }
    var symbol: String {
        switch self {
        case .stress: "σ"
        case .strain: "ε"
        case .displacement: "δ"
        case .moment: "M"
        case .shear: "V"
        case .force: "N"
        }
    }
    var beamMeaning: String {
        switch self {
        case .stress: "Top fibre · tension +"
        case .strain: "Top fibre · tension +"
        case .displacement: "Downward +"
        case .moment: "Top in tension +"
        case .shear: "V = −dM/dx"
        case .force: "Tension +"
        }
    }
    static let beamCases: [Field] = [.stress,.displacement,.strain,.moment,.shear]
    static let trussCases: [Field] = [.stress,.displacement,.strain,.force]

    func beamValue(_ p: BeamStation) -> Double {
        switch self {
        case .stress: p.stress*1e-6
        case .strain: p.strain*1e6
        case .displacement: p.displacement*1e3
        case .moment: p.moment
        case .shear: p.shear
        case .force: 0
        }
    }
    func memberValue(_ result: TrussSolution, _ index: Int) -> Double {
        if self == .displacement { return result.displacements[index].norm*1e3 }
        let member = result.members[index]
        switch self {
        case .stress: return member.stress*1e-6
        case .strain: return member.strain*1e6
        case .force: return member.force
        default: return 0
        }
    }
}

enum Study: Equatable, Sendable {
    case none(String)
    case beam(BeamSolution)
    case truss(TrussSolution)

    init(part: Part?) {
        guard let part else { self = .none("Select a beam or a truss to begin."); return }
        do {
            if part.kind == .truss { self = .truss(try TrussSolution(part)) }
            else if part.kind == .beam { self = .beam(try BeamSolution(BeamInput(part))) }
            else { self = .none("Use an unmodified beam or planar truss. Solid components have no general 3D stress solver.") }
        } catch { self = .none(error.localizedDescription) }
    }
    var problem: String? { if case .none(let explanation) = self { explanation } else { nil } }
    var fields: [Field] { if case .truss = self { Field.trussCases } else { Field.beamCases } }
    var maxMotion: Double {
        switch self {
        case .none: 0
        case .beam(let b): b.peakDisplacement
        case .truss(let t): t.peakDisplacement
        }
    }
    var gain: Double {
        guard maxMotion > 0 else { return 1 }
        switch self {
        case .none: return 1
        case .beam(let beam):
            return min(1000,0.095*beam.span/maxMotion)
        case .truss(let t):
            return min(1000,0.20*(t.members.map(\.length).min() ?? 0.01)/maxMotion)
        }
    }
    func peak(_ field: Field) -> Double {
        switch self {
        case .none: return 0
        case .beam(let b):
            switch field {
            case .stress: return b.peakStress/1e6
            case .strain: return b.peakStrain*1e6
            case .displacement: return b.peakDisplacement*1e3
            case .moment: return b.peakMoment
            case .shear: return b.peakShear
            case .force: return 0
            }
        case .truss(let t):
            if field == .displacement { return t.peakDisplacement*1e3 }
            return t.members.indices.map { abs(field.memberValue(t,$0)) }.max() ?? 0
        }
    }

    /// Display-only nodal or cross-section motion. Results retain their true SI magnitude.
    func scene(part: Part, field: Field, factor: Double) throws -> Scene {
        let range = peak(field)
        func color(_ value: Double) -> F3 { fieldColor(range > 0 ? value/range : 0) }
        let geometry: Geometry, colors: [F3]?
        var jump: FieldJump?
        var locations: [Double]?
        switch self {
        case .none: throw StudioError("The active study has no displacement field.")
        case .beam(let b):
            let stations = b.displaySections
            var base = try Primitives.build(part,cuts:stations.count-1)
            let ringSize = base.mesh.vertices.count / stations.count
            var tint = [F3]()
            var fractions = [Double]()
            for i in base.mesh.vertices.indices {
                let p = base.mesh.vertices[i], station = stations[i/ringSize]
                base.mesh.vertices[i] = station.position(span:b.span,factor:factor,y:p.y,z:p.z)
                fractions.append(station.x == b.a ? b.load.fraction : station.x/b.span)
                let y = (field == .stress || field == .strain) ? p.y*2 / b.input.size.height : 1
                tint.append(color(field.beamValue(station)*y))
            }
            if field == .shear, b.a>0, b.a<b.span, b.load.force != 0,
               let ring = stations.firstIndex(where:{ $0.x == b.a }) {
                let start = ring*ringSize
                jump = FieldJump(ring:start..<(start+ringSize),incoming:color(b.at(b.a,left:true).shear))
            }
            locations = fractions
            geometry = base
            colors = tint
        case .truss(let result):
            let t = result.truss
            let points = t.nodes.indices.map { t.nodes[$0].point + result.displacements[$0]*factor }
            let memberColors = t.bars.indices.map { j -> F3 in
                let member = t.bars[j]
                if field == .displacement {
                    let avg = (result.displacements[member.a].norm + result.displacements[member.b].norm)*500
                    return color(avg)
                }
                return color(field.memberValue(result,j))
            }
            (geometry,colors) = try t.geometry(radius:part.size.radius, displaced:points, colors:memberColors)
        }
        var shown = part
        shown.hidden = false
        return Scene(bodies:[Body(part:shown,geometry:geometry,frame:Frame(),field:colors,jump:jump,locations:locations)])
    }
}

func fieldColor(_ normalized: Double) -> F3 {
    let stops = [F3(0.085,0.28,0.96),F3(0.025,0.73,1),F3(0.80,0.90,0.98),F3(1,0.70,0.12),F3(1,0.20,0.095)]
    let f = normalized.isFinite ? Float(normalized.clamped(-1,1)+1)*2 : 2
    let i = min(3,Int(f))
    return stops[i] + (stops[i+1]-stops[i])*(f-Float(i))
}
