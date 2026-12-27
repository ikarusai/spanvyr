import Foundation

struct ParameterSummary: Encodable {
    struct Target: Encodable {
        let part:String
        let link:ParameterLink
        let mm:Double
    }
    let revision:String
    let book:ParameterBook
    let values:[String:Double]
    let links:[Target]
}

/// Formulas use millimetre numbers and dimensionless coefficients. Only the
/// destination converts to SI. A link never reads a mutable scene or UI value.
enum DrivenField: String, Codable, CaseIterable, Sendable, Identifiable {
    case length = "length_mm", width = "width_mm", height = "height_mm"
    case radius = "radius_mm", wall = "wall_mm"
    case x = "x_mm", y = "y_mm", z = "z_mm"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .x: "Local X"
        case .y: "Local Y"
        case .z: "Local Z"
        default: String(rawValue.dropLast(3)).capitalized
        }
    }
    var path: WritableKeyPath<Part, Double> {
        switch self {
        case .length: \.size.length
        case .width: \.size.width
        case .height: \.size.height
        case .radius: \.size.radius
        case .wall: \.size.wall
        case .x: \.pose.origin.x
        case .y: \.pose.origin.y
        case .z: \.pose.origin.z
        }
    }
    func accepts(_ p: Part) -> Bool {
        switch self {
        case .x,.y,.z: true
        default: ParameterCode.fields(p).contains { $0.0 == rawValue }
        }
    }
}

struct DesignVariable: Codable, Equatable, Sendable, Identifiable {
    var name: String
    var expression: String
    var id: String { name }
    var literal: Double? {
        guard let result = Double(expression.trimmingCharacters(in:.whitespaces)), result.isFinite else { return nil }
        return result
    }
    static func valid(_ s: String) -> Bool {
        let bytes = s.utf8
        func letter(_ v:UInt8) -> Bool { (65...90).contains(v) || (97...122).contains(v) || v == 95 }
        return (1...36).contains(bytes.count) && bytes.first.map(letter) == true &&
            bytes.allSatisfy { letter($0) || (48...57).contains($0) }
    }
}

struct ParameterLink: Codable, Equatable, Sendable, Identifiable {
    var part: UUID
    var field: DrivenField
    var expression: String
    var id: String { part.uuidString + "." + field.rawValue }
}

struct DesignPreset: Codable, Equatable, Sendable, Identifiable {
    var name: String
    var inputs: [String:Double]
    var id: String { name }
}

struct ParameterBook: Codable, Equatable, Sendable {
    var variables: [DesignVariable] = [] {
        didSet {
            if oldValue != variables, let previous = program {
                program = SharedCode.revising(previous,from:oldValue,to:variables)
            }
        }
    }
    var links: [ParameterLink] = []
    var presets: [DesignPreset] = []
    var program:String?
    var isEmpty: Bool { variables.isEmpty && links.isEmpty && presets.isEmpty && program == nil }

    static func decode(_ bytes:Data) throws -> Self {
        try ProjectFile.rejectDuplicateKeys(bytes)
        let book = try JSONDecoder().decode(ParameterBook.self,from:bytes)
        try ProjectFile.checkKeys(JSONSerialization.jsonObject(with:bytes),JSONSerialization.jsonObject(with:jsonBytes(book)))
        return book
    }

    func matches(_ preset:DesignPreset) -> Bool {
        let inputs = variables.filter { $0.literal != nil }
        return inputs.count == preset.inputs.count && inputs.allSatisfy { preset.inputs[$0.name] == $0.literal }
    }

    /// Reuse the evaluator's token ranges so names like e, d and d1 do not
    /// affect unrelated identifiers or the exponent of a numeric literal.
    mutating func rename(_ old:String,to new:String) throws {
        guard let index = variables.firstIndex(where:{ $0.name == old }) else { throw StudioError("Unknown project parameter.") }
        if old == new { return }
        try require(DesignVariable.valid(new) && !variables.contains(where:{ $0.name == new }),"Use a unique parameter name.")
        let values = try values()
        func rewrite(_ expr:String) throws -> String {
            var parser = NumericExpression(bytes:Array(expr.utf8),values:values,named:true)
            _ = try parser.parse()
            return parser.rewritten { $0 == old ? new : $0 }
        }
        var candidate = self
        candidate.variables[index].name = new
        for i in variables.indices { candidate.variables[i].expression = try rewrite(variables[i].expression) }
        for i in links.indices { candidate.links[i].expression = try rewrite(links[i].expression) }
        for i in presets.indices where presets[i].inputs[old] != nil {
            try require(presets[i].inputs[new] == nil,"A saved configuration already uses this name.")
            candidate.presets[i].inputs[new] = candidate.presets[i].inputs.removeValue(forKey:old)
        }
        _ = try candidate.values()
        self = candidate
    }

    /// List every target driven by a given input, including transitive uses.
    func usage(_ known:[String:Double]) throws -> [String:[ParameterLink]] {
        func dependencies(_ expr:String) throws -> Set<String> {
            var parser = NumericExpression(bytes:Array(expr.utf8),values:known,named:true)
            _ = try parser.parse()
            return Set(parser.references.map(\.name))
        }
        let refs = try Dictionary(uniqueKeysWithValues:variables.map { ($0.name,try dependencies($0.expression)) })
        var result = [String:[ParameterLink]]()
        for link in links {
            var pending = try dependencies(link.expression), seen = Set<String>()
            while let key = pending.popFirst() {
                if !seen.insert(key).inserted { continue }
                result[key,default:[]].append(link)
                if let dependency = refs[key] { pending.formUnion(dependency.subtracting(seen)) }
            }
        }
        return result
    }

    static func evaluate(_ text:String, _ known:[String:Double]) throws -> Double {
        try require(text.utf8.count <= 512,"Limit each formula to 512 bytes.")
        var parser = NumericExpression(bytes:Array(text.utf8),values:known,named:true)
        let result = try parser.parse()
        try require(result.isFinite && abs(result) <= 1e12,"Formula exceeds the supported numeric range.")
        return result
    }

    func values() throws -> [String:Double] { try resolved().values }

    /// Resolve independent definitions first. No recursive graph traversal or
    /// execution order dependency, even when a 64-node graph is reversed.
    func resolved() throws -> (values:[String:Double],order:[DesignVariable]) {
        let names = Set(variables.map(\.name))
        try require(variables.count <= 64 && names.count == variables.count, "Use up to 64 uniquely named parameters.")
        try require(names.allSatisfy(DesignVariable.valid),"Use a letter or underscore first and up to 36 ASCII letters, digits or underscores.")
        var solved = [String:Double]()
        var order = [DesignVariable]()
        var pending = variables
        while !pending.isEmpty {
            var deferred = [DesignVariable]()
            for v in pending {
                do {
                    solved[v.name] = try Self.evaluate(v.expression,solved)
                    order.append(v)
                }
                catch let miss as NumericExpression.Missing {
                    try require(names.contains(miss.name),v.name+" refers to an unknown parameter “"+miss.name+"”.")
                    deferred.append(v)
                } catch { throw StudioError(v.name+" · "+error.localizedDescription) }
            }
            try require(deferred.count < pending.count, "Circular dependency involving "+deferred.prefix(5).map(\.name).joined(separator:", ")+".")
            pending = deferred
        }
        return (solved,order)
    }

    func assignments(_ parts:[Part]) throws -> [(index:Int,link:ParameterLink,mm:Double)] {
        let known = try values()
        if let program { try SharedCode.verify(program,in:self) }
        try require(links.count <= 256 && Set(links.map(\.id)).count == links.count,"A dimension can have only one formula. Limit the project to 256 links.")
        try require(presets.count <= 24 && Set(presets.map(\.name)).count == presets.count,"Use up to 24 uniquely named configurations.")
        for preset in presets {
            try validateText(preset.name,"Configuration name")
            try require((1...64).contains(preset.inputs.count) && preset.inputs.allSatisfy { DesignVariable.valid($0.key) && abs($0.value) <= 1e12 },
                        "Invalid configuration inputs.")
        }
        return try links.map { link in
            guard let index = parts.firstIndex(where:{ $0.id == link.part }) else {
                throw StudioError("Remove the parameter link to "+link.field.title+" before deleting this component.")
            }
            let target = parts[index]
            try require(link.field.accepts(target),"Unlink "+target.name+" · "+link.field.title+" before changing its profile.")
            do { return (index,link,try Self.evaluate(link.expression,known)) }
            catch let miss as NumericExpression.Missing { throw StudioError(link.field.title+" refers to unknown “"+miss.name+"”.") }
            catch { throw StudioError(target.name+" · "+link.field.title+" · "+error.localizedDescription) }
        }
    }

    func verify(_ parts:[Part]) throws {
        for (i,link,n) in try assignments(parts) {
            let expected = n/1000, actual = parts[i][keyPath:link.field.path]
            try require(abs(actual-expected) <= max(expected.ulp,actual.ulp)*16,
                        parts[i].name+" · "+link.field.title+" is driven by “"+link.expression+"”. Change it in Parameters or unlink it first.")
        }
    }

    mutating func capture(_ name:String) throws {
        let literal = variables.compactMap { v -> (String,Double)? in
            guard let n = v.literal else { return nil }
            return (v.name,n)
        }
        try require(!literal.isEmpty,"Add at least one numeric input before saving a configuration.")
        try require(!presets.contains { $0.name == name },"Choose a new configuration name.")
        _ = try values()
        presets.append(DesignPreset(name:name,inputs:Dictionary(uniqueKeysWithValues:literal)))
    }

    mutating func restore(_ name:String) throws {
        guard let preset = presets.first(where:{ $0.name == name }) else { throw StudioError("Unknown configuration.") }
        try require(Set(preset.inputs.keys) == Set(variables.filter { $0.literal != nil }.map(\.name)),
                    "This configuration uses different numeric inputs. Its formulas have not been changed.")
        for i in variables.indices {
            if let n = preset.inputs[variables[i].name] { variables[i].expression = String(n) }
        }
    }

    func link(_ id: UUID,_ field: DrivenField) -> ParameterLink? { links.first { $0.part == id && $0.field == field } }
}

extension Project {
    /// Validate a complete candidate so a thickness and its dependent section
    /// can change together. No intermediate geometry is ever committed.
    func applying(_ book:ParameterBook) throws -> Project {
        var next = self
        let assignments = try book.assignments(parts)
        for (i,link,value) in assignments {
            let path = link.field.path
            if parts[i][keyPath:path] == value/1000 { continue }
            try require(!parts[i].locked,"Unlock "+parts[i].name+" to change "+link.field.title+".")
            next.parts[i][keyPath:path] = value/1000
            if ![.x,.y,.z].contains(link.field) { next.parts[i].parameterCode = nil }
        }
        next.parameters = book.isEmpty ? nil : book
        next.updateFormat()
        try next.validate()
        return next
    }
}
