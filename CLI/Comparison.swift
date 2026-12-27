import Foundation

/// Compare two fully regenerated snapshots using the native revision viewer.
/// Keep rule definitions with each result so a relaxed limit is visible.
struct Comparison: Encodable {
    struct Change: Encodable {
        let id: UUID
        let name, change: String
        let details: [String]
    }
    struct State: Encodable {
        let revision, status: String
        let mass_kg: Double
        let center_m: V3?
        let results: [CheckResult]
        init(_ project: Project, _ scene: Scene) throws {
            let verification = try Verification(project, scene)
            revision = verification.revision
            status = verification.status
            mass_kg = scene.mass
            center_m = scene.center
            results = verification.results
        }
    }
    let before, after: State
    let components: [Change]
    let parametersChanged, viewsChanged: Bool

    init(_ prior: Project, _ project: Project, _ scene: Scene) throws {
        let comparison = try RevisionDiff(prior, project, scene)
        // RevisionDiff marks production copies for display. Use the full
        // regenerated scene for verification, including construction tools.
        let original = try Scene.evaluate(prior, previous: comparison.before)
        before = try State(prior, original)
        after = try State(project, scene)
        components = comparison.rows.map {
            Change(id: $0.id, name: $0.name, change: $0.change, details: $0.details)
        }
        parametersChanged = prior.parameters != project.parameters
        viewsChanged = prior.views != project.views
    }
}
