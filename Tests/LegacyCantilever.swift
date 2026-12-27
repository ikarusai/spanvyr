import Foundation

// Historical 0.2 response used only for compatibility checks in BeamTests.
enum InputError: String, Error, LocalizedError {
    case invalidDimension = "Check the beam dimensions. They must be positive and finite."
    case invalidWall = "The wall must leave an open space inside the section."
    case invalidMaterial = "Use positive, finite values for stiffness and density."
    case invalidForce = "Enter a finite, non-negative load."
    case outOfRange = "One or more inputs are outside the lab’s range."
    var errorDescription: String? { rawValue }
}

enum ModelLimit: String, CaseIterable {
    case short = "Short beam"
    case largeBend = "Large deflection"
    case highStrain = "High strain"

    var explanation: String {
        switch self {
        case .short: return "Length is under 10 times the height. Shear deformation may matter."
        case .largeBend: return "Tip motion exceeds 5% of the length. Small-deflection theory may be inaccurate."
        case .highStrain: return "Peak strain exceeds 0.2%. Check the material’s linear range before interpreting this estimate."
        }
    }
}

/// A uniform Euler–Bernoulli cantilever, built in at x = 0, with a downward
/// point load at x = L. Deflection is positive down. Stress and strain below
/// are outer-fibre magnitudes. The top is in tension for this load direction.
struct Cantilever: Equatable {
    let section: Section
    let length, force, modulus, density: Double

    init(section: Section, length: Double, force: Double, modulus: Double, density: Double) throws {
        let s = section
        guard [length, s.width, s.height].allSatisfy({ $0.isFinite && $0 > 0 }) else {
            throw InputError.invalidDimension
        }
        guard s.wall.isFinite && s.wall >= 0 else { throw InputError.invalidWall }
        if s.profile != .solid {
            let walls = s.profile == .box ? 2.0 : 1.0
            guard s.wall > 0, 2 * s.wall < s.height, walls * s.wall < s.width else {
                throw InputError.invalidWall
            }
        }
        guard [modulus, density].allSatisfy({ $0.isFinite && $0 > 0 }) else {
            throw InputError.invalidMaterial
        }
        guard force.isFinite && force >= 0 else { throw InputError.invalidForce }
        self.section = s
        self.length = length
        self.force = force
        self.modulus = modulus
        self.density = density
        guard [s.area, s.inertia, mass, stiffness].allSatisfy({ $0.isFinite && $0 > 0 }),
              [tip, stress, strain, tipSlope].allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw InputError.outOfRange
        }
    }

    var stiffness: Double { 3 * modulus * section.inertia / (length * length * length) } // N/m
    var tip: Double { force / stiffness }                                               // m
    var tipSlope: Double { 1.5 * tip / length }                                         // rad, linearised
    var stress: Double { force * length * (section.height / 2) / section.inertia }        // Pa
    var strain: Double { stress / modulus }                                               // m/m
    var mass: Double { density * section.area * length }                                  // kg

    /// Evaluate along the span at t = x/L. W(t) is normalised by tip motion
    /// analytically so the unloaded beam is a well-defined flat line.
    static func shape(_ t: Double) -> Double { t * t * (3 - t) / 2 }
    static func shapeSlope(_ t: Double) -> Double { 1.5 * t * (2 - t) }

    func deflection(at t: Double) -> Double { tip * Self.shape(t) }
    func stress(at t: Double) -> Double { stress * (1 - t) }
    func strain(at t: Double) -> Double { strain * (1 - t) }
    func mass(to t: Double) -> Double { mass * t }

    // These are screening heuristics for the teaching model, not failure criteria.
    var limits: [ModelLimit] {
        var result = [ModelLimit]()
        if length / section.height < 10 - 1e-10 { result.append(.short) }
        if tip / length > 0.05 + 1e-12 { result.append(.largeBend) }
        if strain > 0.002 + 1e-12 { result.append(.highStrain) }
        return result
    }
}
