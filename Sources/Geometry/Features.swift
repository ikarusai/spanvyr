import Foundation
import simd

enum FormKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case extrude, revolve, sweep, loft
    var id: Self { self }
    var label: String { rawValue.capitalized }
    var usesDepth: Bool { self == .extrude || self == .loft }
}

/// Profile in XY. Extrusion and loft advance in +Z. Revolve about Y. Sweep along an arc in YZ.
struct Form: Codable, Equatable, Sendable {
    var kind = FormKind.extrude
    var radius = 0.065
    var angle = Double.pi/2
    var scale = 0.6

    func validate() throws {
        try require((0.00001...10).contains(radius), "Use a radius or offset from 0.01 to 10,000 mm.")
        try require((Double.pi/180...2*Double.pi).contains(angle), "Use an angle between 1° and 360°.")
        if kind == .sweep { try require(angle <= .pi, "Circular sweeps are limited to 180°.") }
        try require((0.05...8).contains(scale), "Loft end scale must be between 0.05 and 8.")
    }
}

enum FeatureKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case hole, fillet, chamfer, shell, union, subtract, intersect
    var id: Self { self }
    var boolean: Bool { self == .union || self == .subtract || self == .intersect }
    var label: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .hole: "circle.dotted"
        case .fillet: "rectangle"
        case .chamfer: "octagon"
        case .shell: "cube.transparent"
        case .union: "square.on.square"
        case .subtract: "minus.square"
        case .intersect: "square.on.square.intersection.dashed"
        }
    }
}

struct Feature: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var kind: FeatureKind
    var axis = Axis.y
    var amount = 0.002
    var offset = V2.zero
    var allEdges = false
    var operand: UUID?
    var suppressed = false

    func validate() throws {
        try require((0.00001...10).contains(amount), "Use a feature size between 0.01 and 10,000 mm.")
        try require(offset.finite && offset.norm <= 10, "Use a hole centre within 10 m of the part origin.")
        try require(kind.boolean == (operand != nil), kind.boolean ? "Select a Boolean tool component." : "This operation cannot take a tool component.")
    }

    var summary: String {
        if suppressed { return "Suppressed" }
        if kind.boolean { return "Linked part" }
        let direction = (kind == .fillet || kind == .chamfer) && allEdges ? "All" : axis.rawValue
        return direction + " · " + millimetres(amount,places:4)
    }
}

extension Part {
    var stack: [Feature] {
        get { features ?? [] }
        set { features = newValue.isEmpty ? nil : newValue }
    }
    var activeFeatures: [Feature] { stack.filter { !$0.suppressed } }
    var requiresKernel: Bool { !activeFeatures.isEmpty || (form ?? Form()).kind != .extrude }
    var toolIDs: [UUID] { activeFeatures.compactMap(\.operand) }
    var canStudyBeam: Bool { kind == .beam && activeFeatures.isEmpty }

    func validateFeatures() throws {
        try require(form == nil || kind == .sketch, "Only sketch components support profile operations.")
        try form?.validate()
        try require(stack.count <= 24 && Set(stack.map(\.id)).count == stack.count, "Use up to 24 distinct features per component.")
        for f in stack { try f.validate() }
    }
}

func dependencyOrder(_ ids: [UUID], _ edges: [UUID:[UUID]]) throws -> [UUID] {
    let known = Set(ids)
    var active = Set<UUID>(), done = Set<UUID>(), result = [UUID]()
    func visit(_ id: UUID) throws {
        if done.contains(id) { return }
        try require(known.contains(id), "A linked component is missing. Detach its dependants or remove the referencing feature first.")
        try require(active.insert(id).inserted, "Circular component dependency. Choose a tool that does not depend on this part.")
        for child in edges[id] ?? [] { try visit(child) }
        active.remove(id)
        done.insert(id)
        result.append(id)
    }
    for id in ids { try visit(id) }
    return result
}

extension Project {
    var constructionIDs: Set<UUID> { Set(parts.flatMap(\.toolIDs)) }
    func componentOrder() throws -> [UUID] {
        let edges = parts.reduce(into: [UUID:[UUID]]()) { graph, p in
            graph[p.id] = p.stack.compactMap(\.operand) + [p.joint?.parent].compactMap { $0 }
        }
        return try dependencyOrder(parts.map(\.id), edges)
    }
}
