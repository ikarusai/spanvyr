import Foundation
import simd

enum DrawingView: String, CaseIterable, Identifiable, Sendable {
    case front = "Front", top = "Top", right = "Right"
    var id: Self { self }
    // The third coordinate increases towards the viewer. All three frames are right-handed.
    func project(_ v:V3) -> V3 {
        switch self {
        case .front: v
        case .top: V3(v.x,-v.z,v.y)
        case .right: V3(-v.z,v.y,v.x)
        }
    }
    func extent(_ span:V3) -> V2 {
        let p = project(span)
        return V2(abs(p.x),abs(p.y))
    }
}

struct DrawingLine: Equatable, Sendable {
    let a,b:V2
    let outline: Bool
}
struct DrawingPlane: Equatable, Identifiable, Sendable {
    let view: DrawingView
    let extent: V2
    let lines: [DrawingLine]
    var id: DrawingView { view }
}

/// Project the placed mesh itself, not transformed component bounding boxes.
/// Curves retain the faceting of the display mesh. Output lines remain vectors.
struct DrawingGeometry: Sendable {
    let bounds: Bounds
    let views: [DrawingPlane]

    init(_ bodies:[Body]) throws {
        try require(!bodies.isEmpty,"There is no geometry to draw.")
        var bounds = Bounds()
        var meshes = [Mesh]()
        for body in bodies {
            let mesh = body.geometry.mesh.transformed(body.frame)
            try mesh.validate()
            bounds.include(mesh.bounds)
            meshes.append(mesh)
        }
        self.bounds = bounds
        var result = [DrawingPlane]()
        for view in DrawingView.allCases {
            try Task.checkCancellation()
            let extent = view.extent(bounds.span)
            let center = bounds.center
            var triangles = [ProjectedFace](), strokes = [ProjectedEdge]()
            for mesh in meshes {
                let points = mesh.vertices.map { view.project($0-center) }
                var neighbors = [Edge:EdgeState]()
                for t in mesh.faces {
                    let a = points[t.x], b = points[t.y], c = points[t.z]
                    let cross = simd_cross(b-a,c-a)
                    guard cross.z>1e-9*cross.norm else { continue }
                    let n = cross/cross.norm
                    triangles.append(ProjectedFace(a,b,c,n))
                    for k in 0..<3 {
                        let key = Edge(t[k],t[(k+1)%3])
                        if var state = neighbors[key] {
                            state.shared = true
                            state.crease = simd_dot(n,state.normal) < 0.906307787 // 25 degrees
                            neighbors[key] = state
                        } else { neighbors[key] = EdgeState(normal:n) }
                    }
                }
                for key in neighbors.keys.sorted() {
                    guard let state = neighbors[key], !state.shared || state.crease else { continue }
                    let a = points[key.a], b = points[key.b]
                    if (a.xy2-b.xy2).norm>1e-12 { strokes.append(ProjectedEdge(a:a,b:b,outline:!state.shared)) }
                }
            }
            let index = try VisibilityIndex(triangles)
            var lines = [DrawingLine](), budget = 8_000_000
            for (j,edge) in strokes.enumerated() {
                if j%128 == 0 { try Task.checkCancellation() }
                var covers = [ClosedRange<Double>]()
                try index.covers(edge,into:&covers,budget:&budget)
                for gap in Self.uncovered(covers) {
                    lines.append(DrawingLine(a:edge.at(gap.lowerBound),b:edge.at(gap.upperBound),outline:edge.outline))
                }
                try require(lines.count <= 120_000,"Too many visible lines. Select one component for the drawing.")
            }
            try require(!lines.isEmpty,"Projection produced no visible edges. Check the mesh.")
            result.append(DrawingPlane(view:view,extent:extent,lines:lines))
        }
        views = result
    }

    static func uncovered(_ covers:[ClosedRange<Double>]) -> [ClosedRange<Double>] {
        var start = 0.0
        var gaps = [ClosedRange<Double>]()
        for c in covers.sorted(by:{ $0.lowerBound < $1.lowerBound }) {
            if c.lowerBound-start > 1e-10 { gaps.append(start...c.lowerBound) }
            start = max(start,c.upperBound)
            if start >= 1 { break }
        }
        if 1-start > 1e-10 { gaps.append(start...1) }
        return gaps
    }
}

private extension V3 {
    var xy2: V2 { V2(x,y) }
}

private struct EdgeState {
    let normal: V3
    var shared = false
    var crease = false
}

private struct ProjectedEdge {
    let a,b:V3
    let outline:Bool
    func at(_ t:Double) -> V2 { a.xy2 + t*(b.xy2-a.xy2) }
    func overlaps(_ bounds:Bounds) -> Bool {
        max(a.x,b.x) >= bounds.low.x && min(a.x,b.x) <= bounds.high.x &&
        max(a.y,b.y) >= bounds.low.y && min(a.y,b.y) <= bounds.high.y &&
        min(a.z,b.z) < bounds.high.z - 1e-12
    }
}

private struct ProjectedFace {
    let a,b,c,normal:V3
    let bounds:Bounds
    init(_ a:V3,_ b:V3,_ c:V3,_ n:V3) {
        self.a = a
        self.b = b
        self.c = c
        self.normal = n
        bounds = Bounds(low:simd_min(simd_min(a,b),c),high:simd_max(simd_max(a,b),c))
    }
    /// Clip against the projected triangle's three inside half-planes, then the occluded half-space.
    func hides(_ edge:ProjectedEdge) -> ClosedRange<Double>? {
        var lo = 0.0, hi = 1.0
        func positive(_ x:Double,_ y:Double) -> Bool {
            if x<0 && y<0 { return false }
            if x<0 { lo = max(lo,x/(x-y)) }
            if y<0 { hi = min(hi,x/(x-y)) }
            return hi>lo
        }
        func inside(_ p:V3,_ q:V3) -> Bool {
            let d = q.xy2-p.xy2
            return positive(d.cross(edge.a.xy2-p.xy2),d.cross(edge.b.xy2-p.xy2))
        }
        // Ignore coplanar edges and numerical noise in metre coordinates.
        let tol = max(1e-12,64*max(a.largest,edge.a.largest,edge.b.largest).ulp)
        guard positive(simd_dot(normal,a-edge.a)-tol,simd_dot(normal,a-edge.b)-tol),
              inside(a,b),inside(b,c),inside(c,a),hi>lo else { return nil }
        return lo...hi
    }
}

/// A bounded binary spatial index keeps hidden-line tests local even for distant instances.
private struct VisibilityIndex {
    struct Node {
        let bounds:Bounds
        let range:Range<Int>
        var children:(Int,Int)?
    }
    private var faces:[ProjectedFace]
    private var nodes = [Node]()

    init(_ source:[ProjectedFace]) throws {
        faces = source
        if !faces.isEmpty { _ = try build(faces.indices) }
    }
    private mutating func build(_ range:Range<Int>) throws -> Int {
        try Task.checkCancellation()
        var box = Bounds()
        for j in range { box.include(faces[j].bounds) }
        let index = nodes.count
        nodes.append(Node(bounds:box,range:range))
        if range.count>12 {
            let axis = box.span.x >= box.span.y ? 0 : 1
            let midpoint = range.lowerBound + range.count/2
            faces[range].sort { $0.bounds.center[axis] < $1.bounds.center[axis] }
            let left = try build(range.lowerBound..<midpoint)
            let right = try build(midpoint..<range.upperBound)
            nodes[index].children = (left,right)
        }
        return index
    }

    func covers(_ edge:ProjectedEdge, node:Int = 0, into result:inout [ClosedRange<Double>],budget:inout Int) throws {
        guard nodes.indices.contains(node) else { return }
        let current = nodes[node]
        guard edge.overlaps(current.bounds) else { return }
        if let (left,right) = current.children {
            try covers(edge,node:left,into:&result,budget:&budget)
            try covers(edge,node:right,into:&result,budget:&budget)
        } else {
            budget -= current.range.count
            try require(budget>=0,"This view exceeds the hidden-line calculation budget. Select a single component or reduce patterns.")
            for j in current.range where edge.overlaps(faces[j].bounds) {
                if let interval = faces[j].hides(edge) { result.append(interval) }
            }
        }
    }
}
