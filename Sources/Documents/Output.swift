import Foundation

enum DocumentTab: String, CaseIterable, Identifiable, Sendable {
    case drawing = "Drawing", bill = "Parts list", report = "Report", tools = "Tools"
    var id:Self { self }
    var export:ExportKind? {
        switch self {
        case .drawing:.drawing
        case .report:.report
        case .bill:.bill
        case .tools:nil
        }
    }
}

enum ExportKind: String, CaseIterable, Identifiable, Sendable {
    case drawing = "Technical drawing", report = "Engineering report"
    case stl = "STL mesh", obj = "OBJ mesh", step = "STEP solids"
    case bill = "Bill of materials", simulation = "Static study", trials = "All trials", variants = "Saved variants", sweep = "Configured sweep"
    var id: Self { self }
    var type: String {
        switch self {
        case .drawing,.report: "pdf"
        case .stl: "stl"
        case .obj: "obj"
        case .step: "step"
        default: "csv"
        }
    }
    var title: String { rawValue + (type == "pdf" || type == "csv" ? " · "+type.uppercased() : "") }
    var geometric:Bool { self == .obj || self == .stl || self == .step || self == .drawing }
    static let mesh:[Self] = [.stl,.obj,.step]
    static let tables:[Self] = [.bill,.simulation,.trials,.variants,.sweep]
}

extension OutputSnapshot {
    func issue(_ kind:ExportKind) -> String? {
        if kind.geometric {
            do {
                let solids = try bodies
                if kind == .step {
                    if !SolidKernel.available { return SolidKernel.missing }
                    if solids.contains(where:{ $0.part.kind == .truss }) { return "STEP requires solid parts. Export rod assemblies as OBJ or STL." }
                }
            } catch { return error.localizedDescription }
        }
        switch kind {
        case .bill: return scene.production.isEmpty ? "The parts list is empty." : nil
        case .simulation: return study.problem
        case .trials: return project.readings.isEmpty ? "Add a trial in Experiment first." : nil
        case .variants: return project.variants.isEmpty ? "Save a variant in Optimize first." : nil
        case .sweep:
            if case .beam(let b) = study { return b.peakMoment>0 ? nil : "Apply a bending load before a search." }
            return "Select an unmodified beam for a search."
        default: return nil
        }
    }
    func generate(_ kind:ExportKind) throws -> Data {
        try Task.checkCancellation()
        if let issue = issue(kind) { throw StudioError(issue) }
        let bytes:Data
        switch kind {
        case .drawing: bytes = try DrawingPDF.make(self,geometry:DrawingGeometry(bodies))
        case .report: bytes = try ReportPDF.make(self)
        case .stl: bytes = try MeshExport.stl(bodies)
        case .obj: bytes = try MeshExport.obj(bodies)
        case .step: bytes = try SolidKernel.step(project,scene:scene,scope:scope,selected:selected)
        case .bill: bytes = try Tables.bill(inventory)
        case .simulation: bytes = try Tables.study(study)
        case .trials: bytes = try Tables.experiments(project.readings)
        case .variants: bytes = try Tables.variants(project.variants)
        case .sweep:
            guard case .beam(let b) = study else { throw StudioError("A configured sweep requires a beam.") }
            bytes = try Tables.sweep(Sweep(b.input,project.searchSpec))
        }
        try Task.checkCancellation()
        try require(!bytes.isEmpty,"No export data was produced.")
        return bytes
    }
}
