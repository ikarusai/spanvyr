import Foundation

struct SavedView: Codable, Equatable, Sendable, Identifiable {
    let name:String
    let camera:Camera
    var id:String { name }
    func validate() throws {
        try validateText(name,"View name",max:50)
        try require(camera.angles.finite && camera.angles.norm <= 20 * .pi &&
                    camera.target.finite && camera.target.largest <= 1e6 &&
                    camera.coverage.finite && camera.coverage.x >= 1e-6 && camera.coverage.y >= 1e-6 &&
                    camera.coverage.x <= 1e6 && camera.coverage.y <= 1e6 && (0.04...45).contains(camera.zoom),
                    "Invalid saved camera range.")
    }
}
