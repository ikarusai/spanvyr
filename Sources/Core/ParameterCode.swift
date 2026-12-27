import Foundation

/// A deliberately small subset of Python assignment syntax. No interpreter, dynamic lookup or calls.
enum ParameterCode {
    static func fields(_ p: Part) -> [(String,Double)] {
        let s = p.size
        var values = [(String,Double)]()
        if p.kind.rectangular { values.append(("length_mm",s.length*1000)) }
        if p.kind.rectangular || p.kind == .sketch && (p.form ?? Form()).kind.usesDepth { values.append(("width_mm",s.width*1000)) }
        if p.kind.rectangular || [.cylinder,.tube,.cone].contains(p.kind) { values.append(("height_mm",s.height*1000)) }
        if [.cylinder,.tube,.cone,.sphere,.truss].contains(p.kind) { values.append(("radius_mm",s.radius*1000)) }
        if p.kind == .tube || (p.kind == .beam && s.profile != .solid) { values.append(("wall_mm",s.wall*1000)) }
        values += [("density_kg_m3",p.material.density),("modulus_gpa",p.material.modulus/1e9)]
        if p.kind == .beam { values.append(("force_n",(p.load ?? BeamCase()).force)) }
        return values
    }
    static func generated(_ p: Part) -> String {
        fields(p).map { "part." + $0.0 + " = " + entryLabel($0.1) }.joined(separator:"\n")+"\n"
    }
    static func source(_ p: Part) -> String {
        if let text = p.parameterCode, let parsed = try? applying(text,to:p), fields(parsed).map(\.1) == fields(p).map(\.1) { return text }
        return generated(p)
    }
    static func applying(_ source: String, to original: Part) throws -> Part {
        try require(source.utf8.count <= 8192,"Limit code to 8 KiB.")
        let supported = Dictionary(uniqueKeysWithValues:fields(original))
        var values = [String:Double]()
        var part = original
        for (index,line) in source.components(separatedBy:.newlines).enumerated() {
            let raw = String(line.prefix { $0 != "#" })
            if raw.trimmingCharacters(in:.whitespaces).isEmpty { continue }
            do {
                let halves = raw.components(separatedBy:"=")
                let key = halves[0].trimmingCharacters(in:.whitespaces)
                try require(halves.count == 2 && raw.hasPrefix("part.") && key.utf8.allSatisfy { $0<128 },"Use part.field = expression.")
                let name = String(key.dropFirst(5))
                guard let previous = supported[name] else { throw StudioError("Unknown parameter \(key.prefix(40)).") }
                try require(values[key] == nil,"Duplicate assignment to \(key).")
                var parser = NumericExpression(bytes:Array(halves[1].utf8),values:values)
                let n = try parser.parse()
                values[key] = n
                if n == previous || String(n) == entryLabel(previous) || Double(entryLabel(previous)) == n { continue }
                switch name {
                case "length_mm": part.size.length = n/1000
                case "width_mm": part.size.width = n/1000
                case "height_mm": part.size.height = n/1000
                case "wall_mm": part.size.wall = n/1000
                case "radius_mm": part.size.radius = n/1000
                case "density_kg_m3": part.material.density = n
                case "modulus_gpa": part.material.modulus = n*1e9
                case "force_n":
                    var load = part.load ?? BeamCase()
                    load.force = n
                    part.load = load
                default: throw StudioError("Unsupported field.")
                }
            } catch { throw StudioError("Line \(index+1) · \(error.localizedDescription)") }
        }
        let missing = supported.keys.filter { values["part."+$0] == nil }.sorted()
        try require(missing.isEmpty,"Missing " + missing.joined(separator:", "))
        try part.validate()
        part.parameterCode = source == generated(part) ? nil : source
        return part
    }
}

struct NumericExpression {
    struct Missing: Error { let name: String }
    let bytes: [UInt8]
    let values: [String:Double]
    var named = false
    var position = 0
    var references:[(name:String,range:Range<Int>)] = []
    var here: UInt8 { position < bytes.count ? bytes[position] : 0 }
    var digit: Bool { (48...57).contains(here) }
    var letter: Bool { (65...90).contains(here) || (97...122).contains(here) || here == 95 }
    mutating func spaces() { while here == 32 || here == 9 { position += 1 } }
    func rewritten(_ replacement:(String)->String) -> String {
        var output = [UInt8]()
        output.reserveCapacity(bytes.count)
        var offset = 0
        for token in references {
            output.append(contentsOf:bytes[offset..<token.range.lowerBound])
            output.append(contentsOf:replacement(token.name).utf8)
            offset = token.range.upperBound
        }
        output.append(contentsOf:bytes[offset...])
        return String(decoding:output,as:UTF8.self)
    }
    mutating func parse(limit:Int = 512) throws -> Double {
        try require(bytes.count <= limit,"Expression exceeds \(limit) bytes.")
        let answer = try expression(0,0)
        try require(position == bytes.count,"Only +, −, *, / and parentheses are supported.")
        return answer
    }
    mutating func expression(_ precedence: Int, _ depth: Int) throws -> Double {
        try require(depth < 32,"Expression nesting exceeds the limit.")
        spaces()
        let start = position
        var n: Double
        if here == 40 {
            position += 1
            n = try expression(0,depth+1)
            try require(here == 41,"Missing closing parenthesis.")
            position += 1
        } else if here == 45 || here == 43 {
            let negative = here == 45
            position += 1
            n = try expression(3,depth+1) * (negative ? -1 : 1)
        } else if named ? letter : here == 112 {
            while letter || digit || (!named && here == 46) { position += 1 }
            let name = String(decoding:bytes[start..<position],as:UTF8.self)
            if named && values[name] == nil { throw Missing(name:name) }
            if named { references.append((name,start..<position)) }
            guard let value = values[name] else { throw StudioError("Reference a parameter assigned above this line.") }
            n = value
        } else {
            while digit { position += 1 }
            if here == 46 {
                position += 1
                while digit { position += 1 }
            } else if position-start>1 && bytes[start] == 48 { throw StudioError("Remove leading zeros.") }
            if here == 101 || here == 69 {
                position += 1
                if here == 45 || here == 43 { position += 1 }
                while digit { position += 1 }
            }
            guard let value = Double(String(decoding:bytes[start..<position],as:UTF8.self)), value.isFinite else {
                throw StudioError("Expected a finite number or earlier parameter.")
            }
            n = value
        }
        while true {
            spaces()
            let op = here
            let rank = op == 43 || op == 45 ? 1 : op == 42 || op == 47 ? 2 : 0
            if rank <= precedence { return n }
            position += 1
            let rhs = try expression(rank,depth+1)
            switch op {
            case 43: n += rhs
            case 45: n -= rhs
            case 42: n *= rhs
            default: n /= rhs
            }
            try require(n.isFinite,"Division by zero or overflow.")
        }
    }
}
