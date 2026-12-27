import Foundation

/// Editable nominal teaching inputs. Strength is a user-set screening threshold, never a certified allowable.
struct Material: Codable, Equatable, Hashable, Sendable, Identifiable {
    var name: String
    var density: Double      // kg/m³
    var modulus: Double      // Pa
    var poisson: Double
    var limit: Double        // Pa
    var id: String { name }

    static let aluminium = Self(name: "Aluminium", density: 2700, modulus: 69e9, poisson: 0.33, limit: 200e6)
    static let steel = Self(name: "Steel", density: 7850, modulus: 200e9, poisson: 0.30, limit: 250e6)
    static let pla = Self(name: "PLA", density: 1240, modulus: 3e9, poisson: 0.35, limit: 35e6)
    static let coupon = Self(name: "Coupon · 2.5 GPa", density: 1240, modulus: 2.5e9, poisson: 0.35, limit: 30e6)
    static let brass = Self(name: "Brass", density: 8500, modulus: 100e9, poisson: 0.34, limit: 130e6)
    static let acrylic = Self(name: "Acrylic", density: 1180, modulus: 3.2e9, poisson: 0.35, limit: 40e6)
    static let library = [aluminium, steel, pla, coupon, brass, acrylic]

    func validate() throws {
        try validateText(name, "Material name")
        try require((1...50_000).contains(density), "Density must be 1–50,000 kg/m³.")
        try require((1e5...2e12).contains(modulus), "Young’s modulus must be between 0.0001 and 2,000 GPa.")
        try require(poisson > -1 && poisson < 0.5, "Poisson’s ratio must be greater than −1 and less than 0.5.")
        try require((1e3...50e9).contains(limit), "Choose a stress limit between 0.001 and 50,000 MPa.")
    }
}

enum Finish: String, CaseIterable, Codable, Identifiable, Sendable {
    case cobalt, titanium, graphite, brass, ceramic, teal, coral, violet
    var id: Self { self }
    var rgb: SIMD3<Float> {
        switch self {
        case .cobalt: SIMD3(0.135, 0.49, 0.995)
        case .titanium: SIMD3(0.73, 0.785, 0.85)
        case .graphite: SIMD3(0.26, 0.31, 0.39)
        case .brass: SIMD3(1, 0.65, 0.19)
        case .ceramic: SIMD3(0.935, 0.945, 0.975)
        case .teal: SIMD3(0.065, 0.77, 0.69)
        case .coral: SIMD3(0.985, 0.34, 0.245)
        case .violet: SIMD3(0.61, 0.455, 0.96)
        }
    }
}
