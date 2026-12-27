import Foundation
import simd

typealias V2 = SIMD2<Double>
typealias V3 = SIMD3<Double>
typealias M3 = simd_double3x3
typealias Tri = SIMD3<Int>

struct StudioError: LocalizedError, Equatable {
    let message: String
    init(_ reason: String) { message = reason }
    var errorDescription: String? { message }
}

@inline(__always) func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw StudioError(message) }
}

extension V3 {
    var finite: Bool { x.isFinite && y.isFinite && z.isFinite }
    var norm: Double { simd_length(self) }
    var unit: Self { norm > 1e-15 ? self / norm : .zero }
    var largest: Double { Swift.max(abs(x), abs(y), abs(z)) }
}

extension V2 {
    var finite: Bool { x.isFinite && y.isFinite }
    var norm: Double { simd_length(self) }
    func cross(_ other: Self) -> Double { x * other.y - y * other.x }
}

extension Comparable {
    func clamped(_ lower: Self, _ upper: Self) -> Self { min(upper, max(lower, self)) }
}

enum Axis: String, CaseIterable, Codable, Identifiable, Sendable {
    case x = "X", y = "Y", z = "Z"
    var id: Self { self }
    var index: Int { switch self { case .x: 0; case .y: 1; case .z: 2 } }
    var unit: V3 {
        var u = V3.zero
        u[index] = 1
        return u
    }

    func rotation(_ radians: Double) -> M3 {
        M3(simd_quatd(angle: radians, axis: unit))
    }
}

struct Pose: Codable, Equatable, Sendable {
    var origin = V3.zero
    /// Intrinsic storage as radians. Transform vectors in X, then Y, then Z order.
    var angles = V3.zero
    var frame: Frame {
        Frame(basis: Axis.z.rotation(angles.z) * Axis.y.rotation(angles.y) * Axis.x.rotation(angles.x), origin: origin)
    }

    func validate() throws {
        try require(origin.finite && origin.largest <= 1000, "Position must be within 1,000 m of the local origin.")
        try require(angles.finite && angles.largest <= 20 * .pi, "Enter a rotation within ±3,600°.")
    }
}

/// Orthogonal placement, including a possible reflection for mirrored instances.
struct Frame: Equatable, Sendable {
    var basis = matrix_identity_double3x3
    var origin = V3.zero
    var reflected: Bool { basis.determinant < 0 }
    func point(_ p: V3) -> V3 { basis * p + origin }
    func vector(_ p: V3) -> V3 { basis * p }
    func relative(_ worldPoint: V3) -> V3 { basis.transpose * (worldPoint - origin) }
    func applying(_ local: Self) -> Self { Self(basis: basis * local.basis, origin: point(local.origin)) }
    var inverse: Self { Self(basis: basis.transpose, origin: -(basis.transpose * origin)) }

    var pose: Pose {
        let pitch = asin((-basis[0].z).clamped(-1, 1))
        let nearPole = abs(cos(pitch)) < 1e-8
        let roll = nearPole ? 0 : atan2(basis[1].z, basis[2].z)
        let yaw = nearPole ? atan2(-basis[1].x, basis[1].y) : atan2(basis[0].y, basis[0].x)
        return Pose(origin: origin, angles: V3(roll, pitch, yaw))
    }
}

struct Bounds: Equatable, Sendable {
    var low = V3(repeating: Double.infinity)
    var high = V3(repeating: -Double.infinity)
    var empty: Bool { !(low.x <= high.x && low.y <= high.y && low.z <= high.z) }
    var center: V3 { empty ? .zero : (low + high) * 0.5 }
    var span: V3 { empty ? .zero : high - low }
    var radius: Double { span.norm / 2 }
    var corners: [V3] {
        if empty { return [] }
        return (0..<8).map { i in V3(i & 1 == 0 ? low.x : high.x, i & 2 == 0 ? low.y : high.y, i & 4 == 0 ? low.z : high.z) }
    }
    mutating func include(_ p: V3) {
        low = simd_min(low, p)
        high = simd_max(high, p)
    }
    mutating func include(_ b: Self) {
        if !b.empty { include(b.low); include(b.high) }
    }
    static func around(_ points: [V3]) -> Self { points.reduce(into: Bounds()) { $0.include($1) } }
}

func polygonArea(_ p: [V2]) -> Double {
    guard p.count > 2, p.allSatisfy(\.finite) else { return 0 }
    // Local origin keeps a small profile accurate when drawn far from zero.
    var twice = 0.0
    for i in 1..<(p.count - 1) { twice += (p[i] - p[0]).cross(p[i + 1] - p[0]) }
    return twice * 0.5
}

func polygonCentroid(_ p: [V2]) -> V2? {
    let area = polygonArea(p)
    guard abs(area) > 1e-15, area.isFinite else { return nil }
    var sum = V2.zero
    for i in 1..<(p.count - 1) {
        let a = p[i] - p[0], b = p[i + 1] - p[0]
        sum += (a + b) * a.cross(b)
    }
    return p[0] + sum / (6 * area)
}

struct Ray: Sendable {
    var eye, direction: V3

    /// Two-sided intersection. Geometry and camera must be in the same frame.
    func hit(_ a: V3, _ b: V3, _ c: V3) -> (distance:Double, weights:V3)? {
        let e = b - a, f = c - a, h = simd_cross(direction, f)
        let det = simd_dot(e, h)
        guard abs(det) > 1e-14 * e.norm * f.norm else { return nil }
        let offset = eye - a
        let u = simd_dot(offset, h) / det
        guard u >= -1e-9 && u <= 1 + 1e-9 else { return nil }
        let q = simd_cross(offset, e)
        let v = simd_dot(direction, q) / det
        guard v >= -1e-9 && u + v <= 1 + 1e-9 else { return nil }
        let t = simd_dot(f, q) / det
        return t > 0 && t.isFinite ? (t,V3(1-u-v,u,v)) : nil
    }
}
