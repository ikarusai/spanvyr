import Foundation
import simd

/// The two traces at a discontinuity share a single, closed surface.
struct FieldJump: Sendable {
    let ring: Range<Int>
    let incoming: SIMD3<Float>
}

struct Body: Sendable {
    let part: Part
    let geometry: Geometry
    var frame: Frame
    var instance = 0
    var field: [SIMD3<Float>]?
    var jump: FieldJump?
    var locations: [Double]? // undeformed span fraction for each display vertex

    var center: V3 { frame.point(geometry.properties.centroid) }
    var bounds: Bounds { Bounds.around(geometry.mesh.bounds.corners.map(frame.point)) }
    var mass: Double { geometry.properties.mass(part.material) }
}

struct Scene: Sendable {
    var bodies = [Body]()
    var generation = UUID()
    var cache: SolidCache?
    var tools = Set<UUID>()
    var frames = [UUID:Frame]()
    var production: [Body] { bodies.filter { !tools.contains($0.part.id) } }

    var visible: [Body] { bodies.filter { !$0.part.hidden } }
    var bounds: Bounds { visible.reduce(into: Bounds()) { $0.include($1.bounds) } }
    var mass: Double { production.reduce(0) { $0 + $1.mass } }
    var center: V3? {
        let total = mass
        guard total > 0 else { return nil }
        return production.reduce(V3.zero) { $0 + $1.center * $1.mass } / total
    }
    func body(_ id: UUID?) -> Body? { bodies.first { $0.part.id == id } }

    func picking(_ ray: Ray, accepting: (V3) -> Bool = { _ in true }) -> (id: UUID, point: V3, location: Double?)? {
        var nearest = Double.infinity, id: UUID?
        var location: Double?
        for body in visible {
            let local = Ray(eye: body.frame.relative(ray.eye), direction: body.frame.basis.transpose * ray.direction)
            if let hit = body.geometry.mesh.hit(local, accepting: { accepting(body.frame.point($0)) }), hit.distance < nearest {
                nearest = hit.distance
                id = body.part.id
                location = nil
                if let table = body.locations, table.count == body.geometry.mesh.vertices.count {
                    let f = hit.triangle
                    let values = V3(table[f.x],table[f.y],table[f.z])
                    location = simd_dot(values,hit.weights).clamped(0,1)
                }
            }
        }
        return id.map { ($0, ray.eye + ray.direction * nearest, location) }
    }

    static func evaluate(_ project: Project, previous: Scene? = nil) throws -> Scene {
        try project.validate()
        var next = Scene()
        next.frames = try project.resolvedFrames()
        next.tools = project.constructionIDs
        let plan = try SolidPlan.make(project, frames:next.frames)
        next.cache = try SolidKernel.resolve(plan, previous:previous?.cache)
        var triangles = 0
        for part in project.parts {
            let geometry: Geometry
            if let advanced = next.cache?.shapes[part.id] {
                geometry = advanced
            } else if let old = previous?.body(part.id), !old.part.requiresKernel, old.part.kind == part.kind, old.part.size == part.size, old.part.sketch == part.sketch, old.part.truss == part.truss {
                geometry = old.geometry
            } else {
                geometry = try Primitives.build(part)
            }
            let base = next.frames[part.id] ?? part.pose.frame
            let frames = part.pattern?.frames(base) ?? [base]
            triangles += geometry.mesh.faces.count * frames.count
            try require(triangles <= 240_000 && next.bodies.count+frames.count <= 500,
                        "Scene exceeds 240,000 triangles or 500 instances. Simplify large patterns or features.")
            for (index,f) in frames.enumerated() {
                try require(f.origin.finite && f.origin.largest <= 2500, "Pattern extends beyond the assembly envelope.")
                next.bodies.append(Body(part:part,geometry:geometry,frame:f,instance:index))
            }
        }
        return next
    }
}



/// Sites in the component's own frame. Nominal datums may be inside an opening or away from a machined face.
enum Landmark: Equatable, Sendable {
    case datum(Anchor), massCentre, vertex(Int)
    func point(on body:Body) throws -> V3 {
        switch self {
        case .datum(let a):
            try require(Anchor.choices(body.part).contains(a),"Choose a datum available on this shape.")
            return body.frame.point(a.point(body.part))
        case .massCentre: return body.center
        case .vertex(let row):
            let vertices = body.geometry.mesh.vertices
            try require(row>0 && row<=vertices.count,"Vertex number is outside the mesh.")
            return body.frame.point(vertices[row-1])
        }
    }
}
