import Foundation
import simd

struct Properties: Equatable, Sendable {
    var volume: Double
    var surface: Double
    var centroid = V3.zero
    var source = "Analytic"
    func mass(_ m: Material) -> Double { volume * m.density }
}

struct Geometry: Equatable, Sendable {
    var mesh: Mesh
    var properties: Properties
}

extension Section {
    /// One exterior loop and optional matching interior, in counterclockwise (Y,Z) order.
    var contours: (outer: [V2], inner: [V2]) {
        let h = height / 2, b = width / 2, t = wall
        func rectangle(_ x: Double, _ y: Double) -> [V2] {
            [V2(-x, -y), V2(x, -y), V2(x, y), V2(-x, y)]
        }
        switch profile {
        case .solid: return (rectangle(h, b), [])
        case .box: return (rectangle(h, b), rectangle(h - t, b - t))
        case .iBeam:
            let d = h - t, w = t / 2
            return ([V2(-h,-b), V2(-d,-b), V2(-d,-w), V2(d,-w), V2(d,-b), V2(h,-b),
                     V2(h,b), V2(d,b), V2(d,w), V2(-d,w), V2(-d,b), V2(-h,b)], [])
        }
    }
}

func perimeter(_ p: [V2]) -> Double {
    p.indices.reduce(0) { sum, i in sum + (p[i] - p[(i + 1) % p.count]).norm }
}

extension Mesh {
    mutating func quad(_ a: Int, _ b: Int, _ c: Int, _ d: Int, reverse: Bool = false) {
        if reverse { faces.append(Tri(a,c,b)); faces.append(Tri(a,d,c)) }
        else { faces.append(Tri(a,b,c)); faces.append(Tri(a,c,d)) }
    }

    /// Straight extrusion. Hollow profiles require matching loops (rectangle or regular ring).
    static func prism(_ outer: [V2], inner: [V2] = [], length: Double, cuts: Int = 1) throws -> Mesh {
        let n = outer.count, stride = outer.count + inner.count
        try require(cuts >= 1 && cuts <= 256 && n >= 3 && n <= 512 && (inner.isEmpty || inner.count == n),
                    "Unsupported profile or subdivision count.")
        var mesh = Mesh()
        let points = outer + inner
        for k in 0...cuts {
            let x = length * (Double(k) / Double(cuts) - 0.5)
            mesh.vertices += points.map { V3(x, $0.x, $0.y) }
            if k == 0 { continue }
            for i in 0..<n {
                let a = i + (k - 1) * stride
                let b = (i + 1) % n + (k - 1) * stride
                mesh.quad(a, b, b + stride, a + stride)
                if !inner.isEmpty { mesh.quad(a + n, b + n, b + n + stride, a + n + stride, reverse: true) }
            }
        }
        let offset = stride * cuts
        if inner.isEmpty {
            let ends = try triangulate(outer)
            for tri in ends {
                mesh.faces.append(Tri(tri.x, tri.z, tri.y))
                mesh.faces.append(tri &+ Tri(repeating: offset))
            }
        } else {
            for i in 0..<n {
                let j = (i + 1) % n
                mesh.quad(i, j, j + n, i + n, reverse: true)
                mesh.quad(offset + i, offset + j, offset + j + n, offset + i + n)
            }
        }
        return mesh
    }

    /// Revolve a meridian from its lower pole to its upper pole, or around a closed annulus.
    static func turned(_ meridian: [V2], closed: Bool = false, divisions n: Int = 64) -> Mesh {
        var mesh = Mesh(), rings = [[Int]]()
        for p in meridian {
            if p.x <= 1e-14 {
                rings.append(Array(repeating: mesh.vertices.count, count: n))
                mesh.vertices.append(V3(0, p.y, 0))
            } else {
                rings.append(Array(mesh.vertices.count..<(mesh.vertices.count + n)))
                for i in 0..<n {
                    let angle = Double(i) * 2 * .pi / Double(n)
                    mesh.vertices.append(V3(p.x * sin(angle), p.y, p.x * cos(angle)))
                }
            }
        }
        if closed, let first = rings.first { rings.append(first) }
        for (lo, hi) in zip(rings, rings.dropFirst()) {
            for i in 0..<n {
                let j = (i + 1) % n
                if lo[i] != lo[j] { mesh.faces.append(Tri(lo[i],lo[j],hi[j])) }
                if hi[i] != hi[j] { mesh.faces.append(Tri(lo[i],hi[j],hi[i])) }
            }
        }
        return mesh
    }
}

enum Primitives {
    static func build(_ p: Part, cuts: Int = 1) throws -> Geometry {
        try p.validate()
        let d = p.size, r = d.radius, h = d.height, l = d.length
        let pi = Double.pi
        let mesh: Mesh, props: Properties
        switch p.kind {
        case .truss:
            guard let truss = p.truss else { throw StudioError("Missing truss.") }
            return try truss.geometry(radius:d.radius).0
        case .sketch:
            guard let sketch = p.sketch else { throw StudioError("Missing sketch definition.") }
            return try sketch.extruded(depth:d.width)
        case .block, .plate, .beam:
            let section = p.kind == .beam ? d.section : Section(profile: .solid, width: d.width, height: h, wall: 0)
            let (outer, inner) = section.contours
            mesh = try .prism(outer, inner: inner, length: l, cuts: cuts)
            props = Properties(volume: l * section.area, surface: 2 * section.area + l * (perimeter(outer) + perimeter(inner)))
        case .cylinder:
            mesh = .turned([V2(0,-h/2), V2(r,-h/2), V2(r,h/2), V2(0,h/2)])
            props = Properties(volume: pi * r * r * h, surface: 2 * pi * r * (r + h))
        case .tube:
            let inner = r - d.wall
            mesh = .turned([V2(inner,-h/2),V2(r,-h/2),V2(r,h/2),V2(inner,h/2)], closed: true)
            let area = pi * (r * r - inner * inner)
            props = Properties(volume: area * h, surface: 2 * (area + pi * (r + inner) * h))
        case .sphere:
            let profile = (0...32).map { i -> V2 in
                let angle = .pi * (Double(i) / 32 - 0.5)
                return V2(r * cos(angle), r * sin(angle))
            }
            mesh = .turned(profile)
            props = Properties(volume: 4 * pi * r * r * r / 3, surface: 4 * pi * r * r)
        case .cone:
            mesh = .turned([V2(0,-h/2), V2(r,-h/2), V2(0,h/2)])
            props = Properties(volume: pi * r * r * h / 3, surface: pi * r * (r + hypot(r,h)), centroid: V3(0,-h/4,0))
        }
        return Geometry(mesh: mesh, properties: props)
    }
}
