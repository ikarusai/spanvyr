import Foundation
import simd

typealias F3 = SIMD3<Float>
typealias F4 = SIMD4<Float>

struct StudioVertex: Sendable {
    var position: F4
    var normal: F4
    var color: F4
}

struct BatchKey: Equatable {
    var generation: UUID
    var selection: UUID?
    var mode: RenderMode
}

/// CPU geometry is shared by the screen and offscreen previews. Camera changes only touch uniforms.
struct RenderBatch {
    var faces = [StudioVertex]()
    var lines = [StudioVertex]()
    var bounds = Bounds()
    var key: BatchKey

    init(scene: Scene, selection: UUID?, mode: RenderMode) {
        key = BatchKey(generation: scene.generation, selection: selection, mode: mode)
        bounds = scene.bounds
        for body in scene.visible { append(body, selected: body.part.id == selection, mode: mode) }
    }

    private mutating func append(_ body: Body, selected: Bool, mode: RenderMode) {
        let mesh = body.geometry.mesh
        let offset = bounds.center
        let pts = mesh.vertices.map { F3(body.frame.point($0) - offset) }
        let normals: [F3] = mesh.faces.map { face in
            let a = mesh.vertices[face.x], b = mesh.vertices[face.y], c = mesh.vertices[face.z]
            return F3(body.frame.vector(simd_cross(b - a, c - a).unit))
        }
        var links = Array(repeating: [Int](), count: pts.count)
        var first = [Edge:Int]()
        var edges = [Edge]()
        let all = mode == .mesh || mode == .wire
        let drawEdges = selected || mode != .solid
        for (i, f) in mesh.faces.enumerated() {
            for k in 0..<3 {
                let a = f[k], b = f[(k + 1) % 3]
                links[a].append(i)
                if drawEdges {
                    let e = Edge(a,b)
                    if let other = first[e] {
                        if all || simd_dot(normals[i], normals[other]) < 0.93 { edges.append(e) }
                        first.removeValue(forKey: e)
                    } else { first[e] = i }
                }
            }
        }
        if drawEdges { edges += first.keys.sorted() }
        let tint = body.part.finish.rgb
        let usesField = body.field?.count == pts.count
        for (i, f) in mesh.faces.enumerated() {
            let n = normals[i]
            for k in 0..<3 {
                let v = f[k]
                var normal = F3.zero
                for adjacent in links[v] where simd_dot(normals[adjacent], n) > 0.93 { normal += normals[adjacent] }
                if simd_length_squared(normal) > 1e-10 { normal = simd_normalize(normal) } else { normal = n }
                var color = usesField ? (body.field?[v] ?? tint) : tint
                if let jump = body.jump, jump.ring.contains(v), f.min() < jump.ring.lowerBound {
                    color = jump.incoming
                }
                faces.append(StudioVertex(position: F4(pts[v],1), normal: F4(normal,0),
                                          color: F4(color, usesField ? 2 : selected ? 1 : 0)))
            }
        }
        let style: Float = mode == .wire ? 3 : all ? 2 : 1
        let lineColor = F4(tint, style * (selected && !usesField ? 1 : -1))
        for edge in edges {
            lines.append(StudioVertex(position: F4(pts[edge.a],1), normal: .zero, color: lineColor))
            lines.append(StudioVertex(position: F4(pts[edge.b],1), normal: .zero, color: lineColor))
        }
    }
}

/// Every field is one aligned Metal float4. Coordinates are relative to the scene centre for precision.
struct Uniforms {
    var right, up, back, focus: F4
    var lightRight, lightUp, lightBack, plane: F4
    var room, screen, settings: F4

    init(lens: Lens, bounds: Bounds, config: DisplaySettings, dark: Bool, pixels: V2) {
        let cam = lens.camera, span = bounds.span
        let radius = max(0.0001, bounds.radius)
        let light = V3(-0.45, 0.88, 0.38).unit
        let lr = simd_cross(Axis.y.unit, light).unit, lu = simd_cross(light, lr)
        let c = bounds.center
        let focusPoint = cam.target - c
        let clip = config.cut?.equation(bounds) ?? SIMD4<Double>(0,0,0,-1)
        let normal = V3(clip.x, clip.y, clip.z)
        right = F4(F3(cam.right), Float(lens.scale * 2 / lens.size.x))
        up = F4(F3(cam.up), Float(lens.scale * 2 / lens.size.y))
        back = F4(F3(cam.back), cam.perspective ? Float(1 / lens.distance) : 0)
        focus = F4(F3(focusPoint), Float(max(radius, focusPoint.norm + radius) * 1.1))
        lightRight = F4(F3(lr), Float(1 / (radius * 1.05)))
        lightUp = F4(F3(lu), Float(0.00075))
        lightBack = F4(F3(light), Float(radius))
        plane = F4(F3(normal), Float(clip.w + simd_dot(normal, c)))
        room = F4(Float(c.x), Float(-span.y / 2), Float(c.z), Float(lens.step))
        screen = F4(Float(pixels.x),Float(pixels.y),Float(lens.scale),Float(pixels.x / lens.size.x))
        settings = F4(dark ? 1 : 0, config.grid ? 1 : 0, config.mode == .wire ? 1 : 0, Float(max(span.x,span.z)))
    }
}
