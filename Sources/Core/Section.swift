import Foundation

enum Profile: String, CaseIterable, Codable, Identifiable {
    case solid, box, iBeam
    var id: Self { self }
    var name: String {
        switch self {
        case .solid: return "Solid"
        case .box: return "Box"
        case .iBeam: return "I-beam"
        }
    }
    var description: String {
        switch self {
        case .solid: return "Solid rectangle"
        case .box: return "Hollow rectangle with uniform wall thickness"
        case .iBeam: return "I-section with equal flange and web thickness"
        }
    }
}

/// All distances in this file are in metres, forces in N and moduli in Pa.
/// The neutral axis of each doubly symmetric section is at half height.
struct Section: Equatable {
    let profile: Profile
    let width, height, wall: Double

    // Both voids in an I-section have the same vertical centroid as the outside
    // rectangle, so their combined width can be subtracted in one operation.
    private var removed: (width: Double, height: Double) {
        switch profile {
        case .solid: return (0, 0)
        case .box: return (width - 2 * wall, height - 2 * wall)
        case .iBeam: return (width - wall, height - 2 * wall)
        }
    }

    var area: Double { width * height - removed.width * removed.height }     // m²

    var inertia: Double {                                                   // m⁴
        func rectangle(_ b: Double, _ h: Double) -> Double { b * h * h * h / 12 }
        return rectangle(width, height) - rectangle(removed.width, removed.height)
    }
}
