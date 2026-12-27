import Foundation

func validateText(_ value: String, _ label: String, max: Int = 80) throws {
    try require(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && value.utf8.count <= max &&
                value.rangeOfCharacter(from: .controlCharacters) == nil,
                "\(label) must contain visible text, up to \(max) UTF-8 bytes.")
}

enum Shape: String, Codable, CaseIterable, Identifiable, Sendable {
    case block, cylinder, sphere, cone, tube, plate, beam, sketch, truss
    var id: Self { self }
    var title: String { self == .block ? "Block / cube" : rawValue.capitalized }
    var icon: String {
        switch self {
        case .block: "cube"
        case .plate: "square.stack.3d.up"
        case .cylinder: "cylinder"
        case .sphere: "globe"
        case .tube: "circle.circle"
        case .cone: "cone"
        case .beam: "rectangle.split.3x1"
        case .sketch: "pencil.and.outline"
        case .truss: "point.3.connected.trianglepath.dotted"
        }
    }
    var rectangular: Bool { self == .block || self == .plate || self == .beam }
}

struct Dimensions: Codable, Equatable, Sendable {
    /// Length measures X, height Y and width Z. Axisymmetric parts run along Y.
    var length = 0.04
    var width = 0.04
    var height = 0.04
    var radius = 0.02
    var wall = 0.003
    var profile: Profile = .solid
    var section: Section { Section(profile: profile, width: width, height: height, wall: wall) }

    func validate(_ kind: Shape) throws {
        try require([length, width, height, radius, wall].allSatisfy { (0.00001...10).contains($0) },
                    "Lengths and radii must be between 0.01 and 10,000 mm.")
        if kind == .tube {
            try require(radius - wall >= 0.000001, "The tube needs a positive inner radius of at least 0.001 mm.")
        }
        if kind == .beam && profile != .solid {
            let sides = profile == .box ? 2.0 : 1.0
            try require(width - sides * wall >= 1e-6 && height - 2 * wall >= 1e-6,
                        "The beam wall must leave at least 0.001 mm clear inside the section.")
        }
    }
}

struct Part: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var kind: Shape
    var size = Dimensions()
    var pose = Pose()
    var material = Material.aluminium
    var finish = Finish.titanium
    var group = "Components"
    var hidden = false
    var locked = false
    var sketch: Sketch?
    var form: Form?
    var features: [Feature]?
    var load: BeamCase?
    var loadCases: [NamedLoad]?
    var truss: Truss?
    var joint: Joint?
    var pattern: Pattern?
    var parameterCode: String?

    static func make(_ kind: Shape) -> Self {
        var part = Self(name: kind.title, kind: kind)
        switch kind {
        case .beam:
            part.name = "Beam"
            part.size = Dimensions(length: 0.24, width: 0.03, height: 0.016, wall: 0.002)
            part.material = .pla
            part.finish = .cobalt
        case .plate: part.size = Dimensions(length: 0.1, width: 0.06, height: 0.006)
        case .block: part.name = "Cube"
        case .cone: part.finish = .brass
        case .sphere: part.finish = .teal
        case .tube: part.size.height = 0.075
        case .sketch:
            part.sketch = .rectangle
            part.size.width = 0.018
            part.finish = .teal
        case .truss:
            part.name = "Warren truss"
            part.truss = .warren
            part.size.radius = 0.0025
            part.finish = .cobalt
        case .cylinder: break
        }
        return part
    }

    func validate() throws {
        try validateText(name, "Component name")
        try require((parameterCode?.utf8.count ?? 0) <= 8192,"Parameter source exceeds 8 KiB.")
        try validateText(group, "Group")
        try size.validate(kind)
        if kind == .sketch {
            guard let sketch else { throw StudioError("This profile is missing its sketch.") }
            _ = try sketch.outline()
        } else { try require(sketch == nil, "Only profile components may carry a sketch.") }
        try require(load == nil || kind == .beam, "Beam loads can only be assigned to a beam.")
        try load?.validate()
        if let loadCases {
            try require(kind == .beam,"Only beams can store beam load cases.")
            try NamedLoad.validate(loadCases)
        }
        if kind == .truss {
            guard let truss else { throw StudioError("This truss is missing its joints and bars.") }
            try require(stack.isEmpty, "Truss members cannot carry solid features.")
            try truss.validate()
        } else { try require(truss == nil,"Only a truss may contain a joint graph.") }
        try pattern?.validate()
        try validateFeatures()
        try pose.validate()
        try material.validate()
    }
}
