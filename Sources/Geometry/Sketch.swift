import Foundation
import simd

enum SketchKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case line = "Line", arc = "Arc", rectangle = "Rectangle", circle = "Circle", polygon = "Polygon"
    var id: Self { self }
    var icon: String {
        switch self {
        case .line: "line.diagonal"
        case .arc: "circle.bottomhalf.filled"
        case .rectangle: "rectangle"
        case .circle: "circle"
        case .polygon: "pentagon"
        }
    }
    var closed: Bool { self != .line && self != .arc }
}

enum DirectionRule: String, CaseIterable, Codable, Identifiable, Sendable {
    case free = "Free", horizontal = "Horizontal", vertical = "Vertical", parallel = "Parallel", normal = "Perpendicular"
    var id: Self { self }
    var relational: Bool { self == .parallel || self == .normal }
}

struct SketchEntity: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var kind: SketchKind
    var start: V2
    var end: V2
    var rise = 0.006           // Signed circular arc sagitta, positive to the left of the directed chord.
    var sides = 6
    var joinPrevious = false
    var closesLoop = false
    var direction = DirectionRule.free
    var reference: UUID?
    var reverse = false
    var sameLength = false
    var fixedLength: Double?
    var length: Double { (end - start).norm }
    var angle: Double { atan2(end.y - start.y, end.x - start.x) }

    /// Resolve only backward references. Each dimension has one driver, so regeneration is deterministic.
    func resolved(after previous: [Self]) throws -> Self {
        try require(start.finite && end.finite && start.norm <= 5 && end.norm <= 5, "Sketch endpoints must be within 5 m of the origin.")
        try require(rise.isFinite && abs(rise) <= 1 && (3...32).contains(sides), "Use 3–32 sides and an arc rise of at most 1 m.")
        if let fixedLength { try require((1e-5...5).contains(fixedLength), "The fixed length must be 0.01–5,000 mm.") }
        try require(!sameLength || fixedLength == nil,"A segment cannot simultaneously match another length and have a fixed length.")
        if kind.closed {
            try require(previous.isEmpty && !joinPrevious && !closesLoop && direction == .free && !sameLength && fixedLength == nil && reference == nil,
                        "Use one closed shape or a continuous chain of lines and arcs.")
        }
        var result = self
        if joinPrevious {
            guard let last = previous.last else { throw StudioError("The first segment has no previous endpoint.") }
            result.start = last.end
        }
        if closesLoop {
            guard previous.count >= 1, let first = previous.first else { throw StudioError("Add a segment before closing the profile.") }
            try require(joinPrevious && !sameLength && direction == .free && fixedLength == nil, "The closing segment is driven by its endpoints.")
            result.end = first.start
        } else if !kind.closed {
            let source = previous.first { $0.id == reference }
            if direction.relational || sameLength {
                try require(source != nil, "Select an earlier reference segment for this constraint.")
            }
            if let reference { try require(previous.contains { $0.id == reference }, "Constraints cannot refer to a later or missing segment.") }
            var axis = end - start
            switch direction {
            case .free: break
            case .horizontal: axis = V2(1,0)
            case .vertical: axis = V2(0,1)
            case .parallel, .normal:
                if let source {
                    let ref = source.end - source.start
                    axis = direction == .parallel ? ref : V2(-ref.y,ref.x)
                }
            }
            let distance = sameLength ? (source?.length ?? 0) : (fixedLength ?? length)
            try require(axis.norm > 1e-10 && distance >= 1e-5, "Use distinct segment endpoints at least 0.01 mm apart.")
            let sign = direction != .free && reverse ? -1.0 : 1.0
            result.end = result.start + axis * (sign * distance / axis.norm)
        }
        try require(result.end.finite && result.end.norm <= 5 && result.length >= 1e-5, "The segment is too small or outside the sketch.")
        if kind == .rectangle {
            try require(abs(end.x - start.x) >= 1e-5 && abs(end.y - start.y) >= 1e-5, "The rectangle needs a width and height of at least 0.01 mm.")
        }
        if kind == .arc { try require(abs(rise) >= 0.00001,"Arc rise cannot be zero. Use a line for a straight edge.") }
        return result
    }

    /// Curve samples are deliberately shared by preview, measurement and solid construction.
    /// The last point of a closed primitive is implicit.
    var points: [V2] {
        switch kind {
        case .line: return [start,end]
        case .rectangle: return [start,V2(end.x,start.y),end,V2(start.x,end.y)]
        case .circle, .polygon:
            let n = kind == .circle ? 96 : sides.clamped(3,32)
            return (0..<n).map { i in
                let a = angle + Double(i) * (2 * .pi / Double(n))
                return start + V2(cos(a),sin(a)) * length
            }
        case .arc:
            let chord = end - start
            guard length >= 1e-8, abs(rise) >= 1e-8 else { return [start,end] }
            let normal = V2(-chord.y, chord.x) / length
            let half = length / 2
            let center = (start + end) / 2 + normal * ((rise*rise - half*half) / (2 * rise))
            let delta = -4 * atan(rise / half)
            let steps = max(4,Int(ceil(96 * abs(delta) / (2 * .pi))))
            let r = start - center
            var points = [start]
            for index in 1..<steps {
                let theta = delta * Double(index) / Double(steps)
                let c = cos(theta), s = sin(theta)
                points.append(center + V2(r.x*c - r.y*s, r.x*s + r.y*c))
            }
            points.append(end)
            return points
        }
    }
}

struct Sketch: Codable, Equatable, Sendable {
    var entities = [SketchEntity]()
    var construction: [V2]?
    var points: [V2] {
        get { construction ?? [] }
        set { construction = newValue.isEmpty ? nil : newValue }
    }
    static var rectangle: Sketch {
        Sketch(entities: [SketchEntity(kind: .rectangle, start: V2(-0.03,-0.02),end: V2(0.03,0.02))])
    }

    func solve() throws -> [SketchEntity] {
        try require(points.count <= 64 && points.allSatisfy { $0.finite && $0.norm <= 5 },"Use up to 64 construction points within 5 m of the sketch origin.")
        try require(!entities.isEmpty && entities.count <= 96, "Use 1–96 sketch elements.")
        try require(Set(entities.map(\.id)).count == entities.count, "Duplicate sketch element identifiers.")
        var resolved = [SketchEntity]()
        for (index,entity) in entities.enumerated() {
            try require(!entity.kind.closed || entities.count == 1, "Make a single closed profile per feature.")
            try require(!entity.closesLoop || index == entities.count - 1,"Only the final segment can close the chain.")
            resolved.append(try entity.resolved(after: resolved))
        }
        return resolved
    }

    func outline() throws -> [V2] {
        let solved = try solve()
        var loop = [V2]()
        for (index,element) in solved.enumerated() {
            if index == 0 { loop.append(contentsOf: element.points) }
            else {
                try require((element.start - solved[index-1].end).norm <= 1e-9, "Gap before edge \(index + 1). Make its start coincident with the previous end.")
                loop += element.points.dropFirst()
            }
        }
        if solved.first?.kind.closed == false, let first = loop.first, let last = loop.last {
            try require((first - last).norm <= 1e-9, "Open outline. Close the final segment back to the first point.")
            loop.removeLast()
        }
        try validateLoop(loop)
        return polygonArea(loop) > 0 ? loop : Array(loop.reversed())
    }
}

struct ProfileMetrics: Equatable, Sendable {
    let area: Double
    let centroid: V2
    let ix, iy: Double
    init(_ loop: [V2]) throws {
        guard let c = polygonCentroid(loop) else { throw StudioError("The profile has no usable area.") }
        centroid = c
        area = abs(polygonArea(loop))
        var xx = 0.0, yy = 0.0
        for i in loop.indices {
            let p = loop[i] - c, q = loop[(i + 1) % loop.count] - c
            let term = p.cross(q) / 12
            xx += (p.y*p.y + p.y*q.y + q.y*q.y)*term
            yy += (p.x*p.x + p.x*q.x + q.x*q.x)*term
        }
        ix = abs(xx); iy = abs(yy)
    }
}

private func segmentCrosses(_ a: V2, _ b: V2, _ c: V2, _ d: V2) -> Bool {
    let epsilon = 1e-10
    func sign(_ p: V2, _ q: V2, _ r: V2) -> Int {
        let delta = q - p
        let value = delta.cross(r - p), tol = delta.norm * epsilon
        return value < -tol ? -1 : value > tol ? 1 : 0
    }
    func inside(_ p: V2, _ q: V2, _ r: V2) -> Bool {
        r.x >= min(p.x,q.x) - epsilon && r.x <= max(p.x,q.x) + epsilon &&
        r.y >= min(p.y,q.y) - epsilon && r.y <= max(p.y,q.y) + epsilon
    }
    let ac = sign(a,b,c), ad = sign(a,b,d), ca = sign(c,d,a), cb = sign(c,d,b)
    return (ac * ad < 0 && ca * cb < 0) || (ac == 0 && inside(a,b,c)) || (ad == 0 && inside(a,b,d)) ||
        (ca == 0 && inside(c,d,a)) || (cb == 0 && inside(c,d,b))
}

func validateLoop(_ points: [V2]) throws {
    let n = points.count
    try require((3...512).contains(n) && points.allSatisfy { $0.finite && $0.norm <= 5 }, "Keep the closed profile within 5 m and 3–512 sampled corners.")
    for i in 0..<n {
        let a = points[i], b = points[(i+1) % n], c = points[(i+2) % n]
        try require((b - a).norm >= 1e-7, "Duplicate or extremely short profile edge.")
        if abs((b - a).cross(c - b)) < 1e-15 && simd_dot(b - a, c - b) < 0 {
            throw StudioError("The profile doubles back on itself.")
        }
        for j in (i + 2)..<max(i + 2,n) where !(i == 0 && j == n - 1) {
            if segmentCrosses(a,b,points[j],points[(j+1)%n]) {
                throw StudioError("The profile crosses or touches itself. Check edges \(i + 1) and \(j + 1).")
            }
        }
    }
    try require(abs(polygonArea(points)) > 1e-12, "The profile must enclose a nonzero area.")
}

extension Sketch {
    func extruded(depth: Double) throws -> Geometry {
        let loop = try outline()
        let metrics = try ProfileMetrics(loop)
        let prism = try Mesh.prism(loop, length: depth)
        let rotation = Frame(basis: M3(columns: (Axis.z.unit, Axis.x.unit, Axis.y.unit)))
        let curved = entities.contains { $0.kind == .arc || $0.kind == .circle }
        let props = Properties(volume: metrics.area * depth, surface: 2 * metrics.area + perimeter(loop) * depth,
                               centroid: V3(metrics.centroid.x,metrics.centroid.y,0),
                               source: curved ? "Chord approximation" : "Polygon")
        return Geometry(mesh: prism.transformed(rotation), properties: props)
    }
}
