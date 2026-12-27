import Foundation

/// One bill line per source component. Pattern copies share a line but never merge different part IDs.
struct BillLine: Identifiable, Sendable {
    let part: Part
    let properties: Properties
    var count: Int
    var id: UUID { part.id }
    var unitMass: Double { properties.mass(part.material) }
    var mass: Double { Double(count)*unitMass }
    var volume: Double { Double(count)*properties.volume }
    var surface: Double { Double(count)*properties.surface }
}

struct Inventory: Sendable {
    let lines: [BillLine]
    let center: V3?
    var count: Int { lines.reduce(0) { $0 + $1.count } }
    var mass: Double { lines.reduce(0) { $0 + $1.mass } }
    var volume: Double { lines.reduce(0) { $0 + $1.volume } }
    var surface: Double { lines.reduce(0) { $0 + $1.surface } }

    init(_ scene:Scene) {
        var aggregate = [BillLine](), indices = [UUID:Int]()
        for body in scene.production {
            if let i = indices[body.part.id] { aggregate[i].count += 1 }
            else {
                indices[body.part.id] = aggregate.count
                aggregate.append(BillLine(part:body.part,properties:body.geometry.properties,count:1))
            }
        }
        lines = aggregate
        center = scene.center
    }
}

enum OutputScope: String, CaseIterable, Identifiable, Sendable {
    case assembly = "Assembly", component = "Component"
    var id: Self { self }
}

extension Scene {
    /// Always called on the unmodified model scene. A component is the one local source before pattern placement.
    func output(_ scope:OutputScope, selected:UUID?) throws -> [Body] {
        switch scope {
        case .assembly:
            let parts = production
            try require(!parts.isEmpty,"Add a component before generating a drawing or exporting geometry.")
            return parts
        case .component:
            guard var source = body(selected), !tools.contains(source.part.id) else {
                throw StudioError("Select a production component. Active Boolean cutters are construction geometry.")
            }
            source.frame = Frame()
            source.instance = 0
            return [source]
        }
    }
}

/// Captured on the main actor. The same value feeds preview, export and test entry points.
struct OutputSnapshot: Sendable {
    let project: Project
    let scene: Scene
    let selected: UUID?
    let scope: OutputScope
    var part: Part? { project.part(selected) }
    var subject: String { scope == .assembly ? project.title : (part?.name ?? "Select component") }
    var bodies: [Body] { get throws { try scene.output(scope,selected:selected) } }
    var inventory: Inventory { Inventory(scene) }
    var study: Study { Study(part:part) }
    var projectionKey: ProjectionKey { ProjectionKey(generation:scene.generation,selected:scope == .component ? selected : nil,scope:scope) }
}

struct ProjectionKey: Equatable, Sendable {
    let generation: UUID
    let selected: UUID?
    let scope: OutputScope
}
