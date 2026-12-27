import Foundation
import simd

struct Edge: Hashable, Sendable, Comparable {
    let a, b: Int
    init(_ i: Int, _ j: Int) { a = min(i, j); b = max(i, j) }
    static func < (lhs: Self, rhs: Self) -> Bool { (lhs.a, lhs.b) < (rhs.a, rhs.b) }
}

struct MeshQuality: Equatable, Sendable {
    var triangles = 0
    var openEdges = 0
    var inconsistent = 0
    var degenerate = 0
    var minimumShape = 1.0
    var volume = 0.0
    var surface = 0.0
    var closed: Bool { triangles > 0 && openEdges == 0 && inconsistent == 0 && degenerate == 0 && volume > 0 }
}

/// Indexed, outward oriented, in SI metres. Edges are inferred from topology.
struct Mesh: Equatable, Sendable {
    var vertices: [V3] = []
    var faces: [Tri] = []
    var bounds: Bounds { Bounds.around(vertices) }

    func validate() throws {
        try require(!vertices.isEmpty && vertices.count <= 200_000 && vertices.allSatisfy { $0.finite && $0.largest < 10_000 },
                    "Empty, oversized or invalid mesh vertices.")
        try require(!faces.isEmpty && faces.count <= 300_000 && faces.allSatisfy { $0.min() >= 0 && $0.max() < vertices.count },
                    "Index out of bounds or unsupported mesh size.")
    }

    func transformed(_ f: Frame) -> Mesh {
        Mesh(vertices: vertices.map(f.point), faces: f.reflected ? faces.map { Tri($0.x, $0.z, $0.y) } : faces)
    }

    mutating func append(_ other: Mesh) {
        let offset = vertices.count
        vertices += other.vertices
        faces += other.faces.map { $0 &+ Tri(repeating: offset) }
    }

    func hit(_ ray: Ray, accepting: (V3) -> Bool = { _ in true }) -> (distance:Double, triangle:Tri, weights:V3)? {
        var nearest = Double.infinity
        var triangle = Tri.zero, weights = V3.zero
        for tri in faces {
            if let hit = ray.hit(vertices[tri.x], vertices[tri.y], vertices[tri.z]),
               hit.distance < nearest, accepting(ray.eye + ray.direction * hit.distance) {
                nearest = hit.distance
                triangle = tri
                weights = hit.weights
            }
        }
        return nearest.isFinite ? (nearest,triangle,weights) : nil
    }

    var quality: MeshQuality {
        var result = MeshQuality(triangles: faces.count)
        var links = [Edge: (count: Int, balance: Int)]()
        let ref = bounds.center
        for f in faces {
            let a = vertices[f.x] - ref, b = vertices[f.y] - ref, c = vertices[f.z] - ref
            let cross = simd_cross(b - a, c - a)
            let area2 = cross.norm
            let denom = simd_length_squared(b - a) + simd_length_squared(c - b) + simd_length_squared(a - c)
            let q = denom > 0 ? 2 * sqrt(3.0) * area2 / denom : 0
            result.minimumShape = min(q, result.minimumShape)
            result.surface += 0.5 * area2
            result.volume += simd_dot(a, cross) / 6
            if !q.isFinite || q < 1e-11 { result.degenerate += 1 }
            for j in 0..<3 {
                let i = f[j], k = f[(j + 1) % 3]
                let edge = Edge(i, k)
                var value = links[edge] ?? (0, 0)
                value.count += 1
                value.balance += i < k ? 1 : -1
                links[edge] = value
            }
        }
        for info in links.values {
            if info.count != 2 { result.openEdges += 1 }
            else if info.balance != 0 { result.inconsistent += 1 }
        }
        return result
    }
}

func triangulate(_ p: [V2]) throws -> [Tri] {
    try require((3...512).contains(p.count) && polygonArea(p) > 1e-15, "Use a closed profile with positive area.")
    var ring = Array(p.indices)
    var result = [Tri]()
    while ring.count > 3 {
        let n = ring.count
        var ear: Int?
        for i in ring.indices {
            let a = ring[(i + n - 1) % n], b = ring[i], c = ring[(i + 1) % n]
            let ab = p[b] - p[a], bc = p[c] - p[b], ca = p[a] - p[c]
            guard ab.cross(bc) > 1e-16 else { continue }
            let containsVertex = ring.contains { k in
                k != a && k != b && k != c &&
                ab.cross(p[k] - p[a]) >= -1e-16 && bc.cross(p[k] - p[b]) >= -1e-16 && ca.cross(p[k] - p[c]) >= -1e-16
            }
            if !containsVertex {
                ear = i
                result.append(Tri(a, b, c))
                break
            }
        }
        guard let ear else { throw StudioError("Cannot triangulate. Check for overlapping or coincident profile edges.") }
        ring.remove(at: ear)
    }
    try require((p[ring[1]] - p[ring[0]]).cross(p[ring[2]] - p[ring[0]]) > 1e-16, "The profile has a degenerate end face.")
    result.append(Tri(ring[0], ring[1], ring[2]))
    return result
}
