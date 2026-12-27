import Foundation

struct Proposal: Codable, Sendable {
    var revision:String
    var part:UUID
    var field:String
    var value:Double
    func preview(in project:Project) throws -> (Part,Double) {
        let current = try project.revision
        try require(current == revision,"Proposal is stale or targets another project. Request a fresh proposal.")
        guard var p = project.part(part), !p.locked, !project.constructionIDs.contains(part), p.kind != .sketch,
              let old = ParameterCode.fields(p).first(where:{ $0.0 == field })?.1, value != old else {
            throw StudioError("Missing, locked, unchanged or unsupported target.")
        }
        if let target = DrivenField(rawValue:field), project.parameters?.link(part,target) != nil {
            throw StudioError("This dimension is linked. Review the driving formula in Parameters.")
        }
        switch field {
        case "length_mm": p.size.length = value/1000
        case "height_mm": p.size.height = value/1000
        case "width_mm": p.size.width = value/1000
        case "radius_mm": p.size.radius = value/1000
        case "wall_mm": p.size.wall = value/1000
        default: throw StudioError("Only length dimensions may be proposed.")
        }
        p.parameterCode = nil
        try p.validate()
        return (p,old)
    }
    static func decode(_ text:String) throws -> Self {
        try require(text.utf8.count <= 2048,"Paste only the proposal object, up to 2 KiB.")
        let bytes = Data(text.utf8)
        try ProjectFile.rejectDuplicateKeys(bytes)
        guard let obj = try JSONSerialization.jsonObject(with:bytes) as? [String:Any],
              Set(obj.keys) == Set(["revision","part","field","value"]) else { throw StudioError("Expected revision, part, field and value only.") }
        return try JSONDecoder().decode(Self.self,from:bytes)
    }
}
