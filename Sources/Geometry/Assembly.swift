import Foundation
import simd

enum AlignMode: String, CaseIterable, Identifiable, Sendable {
    case centers = "Centres", flushLow = "Min to min", flushHigh = "Max to max", after = "Min to max", before = "Max to min"
    var id: Self { self }
}

/// The intended alignment must still hold after child placements and Boolean
/// tools have regenerated. Check actual mesh extents in undeformed world space.
struct BoundsMatch: Sendable {
    let source, target: UUID
    let axis: Axis
    let mode: AlignMode

    func offset(in scene:Scene) throws -> Double {
        guard source != target, let a = scene.body(source), let b = scene.body(target) else {
            throw StudioError("Choose two different components for alignment.")
        }
        let u = Bounds.around(a.geometry.mesh.vertices.map(a.frame.point))
        let v = Bounds.around(b.geometry.mesh.vertices.map(b.frame.point))
        let i = axis.index
        switch mode {
        case .centers: return v.center[i]-u.center[i]
        case .after: return v.high[i]-u.low[i]
        case .before: return v.low[i]-u.high[i]
        case .flushLow: return v.low[i]-u.low[i]
        case .flushHigh: return v.high[i]-u.high[i]
        }
    }

    func verify(_ scene:Scene) throws {
        let gap = try offset(in:scene)
        try require(abs(gap) <= 1e-9,
                    "Linked parts changed during alignment. Choose an independent target or edit the joint or tool placement.")
    }
}

enum JointKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case rigid = "Rigid", hinge = "Hinge", slider = "Slider"
    var id: Self { self }
}

enum Anchor: String, CaseIterable, Identifiable, Codable, Sendable {
    case center = "Origin", left = "−X", right = "+X", base = "−Y", top = "+Y", rear = "−Z", front = "+Z"
    var id: Self { self }
    /// Primitive layout datums stay on the nominal envelope when detail features change.
    func point(_ part: Part) -> V3 {
        let d = part.size
        let h = part.kind == .sphere ? 2*d.radius : d.height
        let extent: V3
        switch part.kind {
        case .block,.plate,.beam: extent = V3(d.length,h,d.width)
        case .sphere,.cylinder,.tube,.cone: extent = V3(2*d.radius,h,2*d.radius)
        case .sketch,.truss: extent = .zero
        }
        let half = extent/2
        switch self {
        case .center: return .zero
        case .left: return V3(-half.x,0,0)
        case .right: return V3(half.x,0,0)
        case .base: return V3(0,-half.y,0)
        case .top: return V3(0,half.y,0)
        case .rear: return V3(0,0,-half.z)
        case .front: return V3(0,0,half.z)
        }
    }
    static func choices(_ p: Part) -> [Self] { p.kind == .sketch || p.kind == .truss ? [.center] : allCases }
}

struct Joint: Codable, Equatable, Sendable {
    var parent: UUID
    var kind = JointKind.rigid
    var axis = Axis.y
    var parentAnchor = Anchor.center
    var childAnchor = Anchor.center
    var value = 0.0       // hinge in radians, slider in metres

    func validate(parent: Part, child: Part) throws {
        try require(parent.id != child.id,"A component cannot attach to itself.")
        try require(Anchor.choices(parent).contains(parentAnchor) && Anchor.choices(child).contains(childAnchor),
                    "Choose the origin for a sketch or truss attachment.")
        try require(value.isFinite && abs(value) <= (kind == .slider ? 100 : 20 * .pi), "Joint travel outside supported range.")
    }

    func driver(_ base: Frame, _ parent: Part) -> Frame {
        let motion = Frame(basis:kind == .hinge ? axis.rotation(value) : matrix_identity_double3x3,
                           origin:kind == .slider ? axis.unit*value : .zero)
        return base.applying(Frame(origin:parentAnchor.point(parent))).applying(motion)
    }

    func frame(parent: Part, child: Part, base: Frame) -> Frame {
        driver(base,parent).applying(child.pose.frame).applying(Frame(origin:-childAnchor.point(child)))
    }

    func localPose(for world: Frame, parent: Part, child: Part, base: Frame) -> Pose {
        driver(base,parent).inverse.applying(world).applying(Frame(origin:childAnchor.point(child))).pose
    }
}

enum Repetition: String, Codable, CaseIterable, Identifiable, Sendable {
    case linear = "Linear", circular = "Circular", mirror = "Mirror"
    var id: Self { self }
}

struct Pattern: Equatable, Codable, Sendable {
    var kind = Repetition.linear
    var axis = Axis.z
    var count = 3
    var pitch = 0.045
    var step = Double.pi / 2
    var pivot = V3.zero

    func validate() throws {
        try require((2...32).contains(count), "A pattern needs 2–32 total instances.")
        try require(pivot.finite && pivot.largest <= 1000 && pitch.isFinite && abs(pitch) <= 100 && step.isFinite && abs(step) <= 2 * .pi,
                    "Pattern dimensions or pivot are outside the model range.")
        if kind == .linear { try require(abs(pitch) >= 1e-5,"Use at least 0.01 mm linear spacing.") }
        if kind == .circular {
            try require(abs(step) >= .pi/1800, "Use at least 0.1° of angular spacing.")
            for i in 1..<count {
                let angle = (Double(i)*step).remainder(dividingBy:2 * .pi)
                try require(abs(angle) > 1e-8,"Two circular instances coincide. Reduce the count or change the angular increment.")
            }
        }
    }

    func frames(_ base: Frame) -> [Frame] {
        switch kind {
        case .linear:
            return (0..<count).map { i in Frame(basis:base.basis,origin:base.origin + axis.unit*(Double(i)*pitch)) }
        case .circular:
            return (0..<count).map { i in
                let r = axis.rotation(Double(i)*step)
                return Frame(basis:r*base.basis,origin:pivot+r*(base.origin-pivot))
            }
        case .mirror:
            var signs = V3(repeating:1)
            signs[axis.index] = -1
            let r = M3(diagonal:signs)
            return [base,Frame(basis:r*base.basis,origin:pivot+r*(base.origin-pivot))]
        }
    }
}

extension Project {
    func resolvedFrames() throws -> [UUID:Frame] {
        try require(Set(parts.map(\.id)).count == parts.count, "Duplicate placement IDs.")
        let lookup = Dictionary(uniqueKeysWithValues:parts.map { ($0.id,$0) })
        var result = [UUID:Frame]()
        for id in try componentOrder() {
            guard let child = lookup[id] else { throw StudioError("Unknown component placement.") }
            if let joint = child.joint {
                guard let parent = lookup[joint.parent], let base = result[joint.parent] else { throw StudioError("The attachment parent is missing.") }
                try joint.validate(parent:parent,child:child)
                result[id] = joint.frame(parent:parent,child:child,base:base)
            } else { result[id] = child.pose.frame }
            try require((result[id]?.origin.largest ?? .infinity) <= 2000, "Assembled component is too far from the origin.")
        }
        return result
    }

    func localPose(_ part: Part, world: Frame, frames: [UUID:Frame]) throws -> Pose {
        guard let joint = part.joint else { return world.pose }
        guard let parent = self.part(joint.parent), let frame = frames[joint.parent] else { throw StudioError("Choose a parent component.") }
        return joint.localPose(for:world,parent:parent,child:part,base:frame)
    }
}

extension Scene {
    func exploded(_ amount: Double) -> Self {
        guard amount > 0 else { return self }
        let origin = bounds.center
        var result = self
        result.generation = UUID()
        for index in bodies.indices {
            let b = bodies[index]
            result.bodies[index].frame.origin += (b.center-origin)*amount
        }
        return result
    }
}

struct Slice {
    var segments = [(V3,V3)]()
    var area = 0.0

    /// Oriented contour integrals. The sum counts components individually, including any overlapping regions.
    static func section(_ model: Scene, cut: CutPlane) -> Slice {
        let equation = cut.equation(model.bounds)
        let normal = V3(equation.x,equation.y,equation.z)
        let ref = model.bounds.center
        var slice = Slice()
        for body in model.visible {
            let mesh = body.geometry.mesh
            let xyz = mesh.vertices.map(body.frame.point)
            let distances = xyz.map { simd_dot($0,normal) + equation.w }
            var twice = 0.0
            for face in mesh.faces {
                var crossings = [V3]()
                for k in 0..<3 {
                    let a = face[k], b = face[(k+1)%3]
                    let u = distances[a], v = distances[b]
                    if (u < -1e-11) != (v < -1e-11) {
                        let lambda = (u/(u-v)).clamped(0,1)
                        crossings.append(xyz[a]+(xyz[b]-xyz[a])*lambda)
                    }
                }
                guard crossings.count == 2, (crossings[0]-crossings[1]).norm > 1e-13 else { continue }
                let faceNormal = simd_cross(xyz[face.y]-xyz[face.x],xyz[face.z]-xyz[face.x])
                let positive = simd_dot(simd_cross(normal,faceNormal),crossings[1]-crossings[0]) > 0
                let a = crossings[positive ? 0 : 1], b = crossings[positive ? 1 : 0]
                twice += simd_dot(simd_cross(a-ref,b-ref),normal)
                slice.segments.append((a,b))
            }
            slice.area += abs(twice)/2
        }
        return slice
    }
}
