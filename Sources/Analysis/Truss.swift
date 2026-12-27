import Foundation
import simd

enum NodeSupport: String, Codable, Equatable, Identifiable, CaseIterable, Sendable {
    case free = "Free", pin = "Pin", rollerY = "Roller · Y fixed", rollerX = "Roller · X fixed"
    var id: Self { self }
    var fixesX: Bool { self == .pin || self == .rollerX }
    var fixesY: Bool { self == .pin || self == .rollerY }
}

struct TrussNode: Equatable, Codable, Sendable {
    var point: V2
    var support = NodeSupport.free
    var load = V2.zero  // N. +X right and +Y up in the local plane.
}

struct TrussBar: Equatable, Codable, Sendable {
    var a,b: Int
    init(_ start: Int, _ end: Int) { a = start; b = end }
}

struct Truss: Equatable, Codable, Sendable {
    var nodes: [TrussNode]
    var bars: [TrussBar]

    static var triangle: Self {
        let nodes = [TrussNode(point:V2(-0.1,0),support:.pin), TrussNode(point:V2(0.1,0),support:.rollerY),
                     TrussNode(point:V2(0,0.1),load:V2(0,-100))]
        return Self(nodes:nodes,bars:[TrussBar(0,1),TrussBar(0,2),TrussBar(2,1)])
    }

    static var warren: Self {
        var nodes = [TrussNode](), bars = [TrussBar]()
        for i in 0...6 {
            let support: NodeSupport = i == 0 ? .pin : i == 6 ? .rollerY : .free
            nodes.append(TrussNode(point:V2(Double(i-3)*0.06,-0.029),support:support,load:V2(0,i == 3 ? -120 : 0)))
            if i > 0 { bars.append(TrussBar(i-1,i)) }
        }
        for i in 0..<6 {
            let j = i+7
            nodes.append(TrussNode(point:V2((Double(i)-2.5)*0.06,0.029)))
            bars.append(TrussBar(i,j))
            bars.append(TrussBar(j,i+1))
            if i > 0 { bars.append(TrussBar(j-1,j)) }
        }
        return Self(nodes:nodes,bars:bars)
    }

    func validate() throws {
        try require((2...80).contains(nodes.count) && (1...240).contains(bars.count), "Use 2–80 joints and 1–240 members.")
        for node in nodes {
            try require(node.point.finite && node.point.norm <= 10,"Truss nodes must be within 10 m of their local origin.")
            try require(node.load.finite && node.load.norm <= 1e6,"Use nodal forces up to 1,000,000 N.")
        }
        var pairs = Set<Edge>()
        for (i,bar) in bars.enumerated() {
            try require(nodes.indices.contains(bar.a) && nodes.indices.contains(bar.b), "Member \(i+1) refers to a missing joint.")
            try require((nodes[bar.b].point-nodes[bar.a].point).norm >= 1e-5,"Member \(i+1) needs at least 0.01 mm between joints.")
            try require(pairs.insert(Edge(bar.a,bar.b)).inserted,"Duplicate member \(i+1). Use one member per node pair.")
        }
    }

    /// Keep a partially constructed graph editable while reporting the exact missing connections.
    var isolatedNodes: [Int] {
        var incident = Set<Int>()
        for bar in bars where nodes.indices.contains(bar.a) && nodes.indices.contains(bar.b) {
            incident.insert(bar.a)
            incident.insert(bar.b)
        }
        return nodes.indices.filter { !incident.contains($0) }
    }

    func length(_ b: TrussBar) -> Double { (nodes[b.b].point - nodes[b.a].point).norm }

    mutating func removeNode(_ index: Int) throws {
        try require(nodes.indices.contains(index), "Node does not exist.")
        nodes.remove(at:index)
        bars = bars.compactMap { b in
            if b.a == index || b.b == index { return nil }
            return TrussBar(b.a > index ? b.a-1 : b.a,b.b > index ? b.b-1 : b.b)
        }
    }
}

struct MemberResult: Equatable, Sendable {
    let length, extensionM, force, strain, stress: Double
}

struct TrussSolution: Sendable, Equatable {
    var truss: Truss
    let area, mass: Double
    let displacements, reactions: [V2]
    let members: [MemberResult]
    let material: Material
    var peakStress: Double { members.map { abs($0.stress) }.max() ?? 0 }
    var peakDisplacement: Double { displacements.map(\.norm).max() ?? 0 }
    var warnings: [String] {
        var notes = [String]()
        if peakStress > material.limit { notes.append("Axial stress exceeds the assumed material limit.") }
        if members.contains(where:{ abs($0.strain)>0.002 }) { notes.append("Axial strain exceeds 0.2%. Check linearity.") }
        if let minLength = members.map(\.length).min(), peakDisplacement > minLength*0.05 {
            notes.append("Large node displacement relative to member length.")
        }
        if members.contains(where:{ $0.force < -1e-8 }) { notes.append("Compression present. Buckling is outside this analysis.") }
        return notes
    }

    init(_ part: Part) throws {
        guard part.kind == .truss, let truss = part.truss else { throw StudioError("Choose a planar truss.") }
        try part.validate()
        if let i = truss.isolatedNodes.first {
            throw StudioError("Joint \(i+1) has no bars. Connect it in Members, remove the joint or undo.")
        }
        self.truss = truss
        material = part.material
        let area = Double.pi * part.size.radius * part.size.radius
        self.area = area
        let ea = part.material.modulus*area, n = truss.nodes.count*2
        var k = Array(repeating:Array(repeating:0.0,count:n),count:n)
        var f = Array(repeating:0.0,count:n)
        var restraints = Set<Int>()
        for (i,node) in truss.nodes.enumerated() {
            f[2*i] = node.load.x
            f[2*i+1] = node.load.y
            if node.support.fixesX { restraints.insert(i*2) }
            if node.support.fixesY { restraints.insert(i*2+1) }
        }
        try require(restraints.count>=3, "The truss is free to move. Add a pin and a roller in a suitable direction.")
        var directions = [V2](), lengths = [Double]()
        for b in truss.bars {
            let vector = truss.nodes[b.b].point - truss.nodes[b.a].point
            let length = vector.norm, axis = vector/length
            lengths.append(length)
            directions.append(axis)
            let ids = [b.a*2,b.a*2+1,b.b*2,b.b*2+1]
            let projection = [-axis.x,-axis.y,axis.x,axis.y]
            for i in 0..<4 {
                for j in 0..<4 { k[ids[i]][ids[j]] += ea/length * projection[i] * projection[j] }
            }
        }
        let x = try SPD.solve(k,f,fixed:restraints)
        let u = truss.nodes.indices.map { V2(x[2*$0],x[2*$0+1]) }
        displacements = u
        var r = truss.nodes.map { -$0.load }
        var results = [MemberResult]()
        for (i,b) in truss.bars.enumerated() {
            let extensionM = simd_dot(directions[i],u[b.b]-u[b.a])
            let strain = extensionM/lengths[i]
            let force = ea*strain
            r[b.a] -= directions[i]*force
            r[b.b] += directions[i]*force
            results.append(MemberResult(length:lengths[i],extensionM:extensionM,force:force,strain:strain,stress:force/area))
        }
        let scale = max(1.0,truss.nodes.reduce(0.0) { $0+$1.load.norm })
        for (i,node) in truss.nodes.enumerated() {
            try require(r[i].finite && u[i].finite, "The truss solution diverged.")
            if !node.support.fixesX { try require(abs(r[i].x)<1e-6*scale,"Truss joint X equilibrium failed."); r[i].x = 0 }
            if !node.support.fixesY { try require(abs(r[i].y)<1e-6*scale,"Truss joint Y equilibrium failed."); r[i].y = 0 }
        }
        reactions = r
        members = results
        mass = lengths.reduce(0,+)*area*part.material.density
    }
}
