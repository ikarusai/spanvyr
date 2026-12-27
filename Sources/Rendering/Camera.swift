import Foundation
import simd

enum ViewAngle: String, CaseIterable, Identifiable {
    case home = "Isometric", front = "Front", top = "Top", right = "Right", back = "Back", left = "Left", bottom = "Bottom"
    var id: Self { self }
    var angles: V2 {
        switch self {
        case .home: V2(.pi/4, asin(1 / sqrt(3.0)))
        case .front: V2(0,0)
        case .top: V2(0,.pi/2)
        case .right: V2(.pi/2,0)
        case .back: V2(.pi,0)
        case .left: V2(-.pi/2,0)
        case .bottom: V2(0,-.pi/2)
        }
    }
}

enum RenderMode: String, CaseIterable, Identifiable {
    case solid = "Solid", edges = "Edges", mesh = "Mesh", wire = "Wireframe"
    var id: Self { self }
    var icon: String {
        switch self {
        case .solid: "cube.fill"
        case .edges: "cube"
        case .mesh: "square.grid.3x3"
        case .wire: "view.3d"
        }
    }
}

struct CutPlane: Equatable, Sendable {
    var axis = Axis.z
    var fraction = 0.5
    var reversed = false

    func equation(_ bounds: Bounds) -> SIMD4<Double> {
        let i = axis.index
        let threshold = bounds.empty ? 0 : bounds.low[i] + fraction * bounds.span[i]
        return SIMD4(axis.unit, -threshold) * (reversed ? -1 : 1)
    }
    func keeps(_ point: V3, in bounds: Bounds) -> Bool {
        simd_dot(equation(bounds), SIMD4(point, 1)) <= 1e-10
    }
}

struct Camera: Codable, Equatable, Sendable {
    var angles = V2(0.56, 0.435)
    var target = V3.zero
    /// Unzoomed camera-space bounding rectangle in metres.
    var coverage = V2(0.42, 0.29)
    var zoom = 1.0
    var perspective = false

    var right: V3 { V3(cos(angles.x), 0, -sin(angles.x)) }
    var back: V3 { V3(sin(angles.x) * cos(angles.y), sin(angles.y), cos(angles.x) * cos(angles.y)) }
    var up: V3 { simd_cross(back, right) }

    mutating func orbit(_ delta: V2) {
        angles.x = (angles.x - delta.x * 0.008).truncatingRemainder(dividingBy: 2 * .pi)
        angles.y = (angles.y + delta.y * 0.008).clamped(-.pi / 2, .pi / 2)
    }

    mutating func pan(_ delta: V2, size: V2) {
        let s = lens(size).scale
        target -= (right * delta.x - up * delta.y) / s
    }

    mutating func magnify(_ factor: Double, at point: V2, size: V2) {
        guard factor.isFinite && factor > 0 else { return }
        let before = lens(size).focalPoint(point)
        zoom = (zoom * factor).clamped(0.04, 45)
        target += before - lens(size).focalPoint(point)
    }

    mutating func fit(_ bounds: Bounds) {
        fit(points: bounds.corners)
    }

    mutating func fit(points: [V3]) {
        zoom = 1
        guard !points.isEmpty else { target = .zero; coverage = V2(0.42, 0.29); return }
        let r = right, u = up, b = back
        var projected = Bounds()
        for p in points { projected.include(V3(simd_dot(r, p), simd_dot(u, p), simd_dot(b, p))) }
        let c = projected.center
        target = r * c.x + u * c.y + b * c.z
        let span = projected.span
        let padding = max(span.largest * 0.04, 1e-5)
        coverage = V2(max(span.x, padding), max(span.y, padding))
        if perspective {
            let allowance = span.z * 0.24
            coverage += V2(repeating: allowance)
        }
    }

    func lens(_ size: V2) -> Lens {
        let w = max(1, size.x), h = max(1, size.y)
        let scale = max(1e-6, min(w * 0.84 / coverage.x, h * 0.72 / coverage.y) * zoom)
        let distance = max(w, h) * 1.55 / scale
        return Lens(camera: self, size: V2(w,h), scale: scale, distance: distance)
    }
}

struct Lens: Sendable {
    var camera: Camera
    var size: V2
    var scale, distance: Double
    var eye: V3 { camera.target + camera.back * distance }

    func focalPoint(_ point: V2) -> V3 {
        let delta = (point - size/2) / scale
        return camera.target + camera.right * delta.x - camera.up * delta.y
    }

    func project(_ p: V3) -> V2 {
        let q = p - camera.target
        let w = camera.perspective ? max(0.001, 1 - simd_dot(q, camera.back) / distance) : 1
        return size / 2 + V2(simd_dot(q, camera.right), -simd_dot(q, camera.up)) * (scale/w)
    }

    /// Direction of a spatial vector in the screen tangent plane at its point
    /// of application. Drop the common positive projection scale for symbols.
    func projectedDirection(_ vector:V3, at point:V3) -> V2 {
        let q = point - camera.target
        let depth = max(0.001*distance,distance - simd_dot(q,camera.back))
        let tangent = camera.perspective ? vector + q*(simd_dot(vector,camera.back)/depth) : vector
        return V2(simd_dot(tangent,camera.right),-simd_dot(tangent,camera.up))
    }

    enum LoadDirection: Equatable {
        case arrow(V2), intoScreen, outOfScreen, absent
    }
    func loadDirection(_ force:V3, at point:V3) -> LoadDirection {
        guard force.finite, force.largest > 0 else { return .absent }
        let scaled = force / force.largest
        let vector = scaled/scaled.norm
        let v = projectedDirection(vector,at:point)
        if v.norm > 0.035 { return .arrow(v/v.norm) }
        return simd_dot(vector,camera.back) > 0 ? .outOfScreen : .intoScreen
    }

    func ray(at point: V2) -> Ray {
        let p = focalPoint(point)
        if camera.perspective { return Ray(eye: eye, direction: (p - eye).unit) }
        return Ray(eye: p + camera.back * 10_000, direction: -camera.back)
    }

    /// Major grid spacing follows the engineering 1, 2, 5 sequence.
    var step: Double {
        let ideal = 92 / scale
        let ten = pow(10.0, floor(log10(ideal)))
        return ten * (ideal/ten < 1.5 ? 1 : (ideal/ten < 3.5 ? 2 : 5))
    }
}

struct DisplaySettings: Equatable, Sendable {
    var mode = RenderMode.edges
    var grid = true
    var dimensions = true
    var cut: CutPlane?
}

extension Scene {
    var framingPoints: [V3] { visible.flatMap { body in body.geometry.mesh.bounds.corners.map(body.frame.point) } }
}
