import Foundation

/// Project-wide numeric Python assignments. A prefix keeps every legal graph
/// name (including Python keywords) unambiguous. The user supplies only the
/// existing variables. Links, configuration names and part IDs stay in the book.
enum SharedCode {
    static let prefix = "p_"
    static let byteLimit = 96*1024

    static func source(_ book:ParameterBook) throws -> String {
        guard !book.variables.isEmpty else { throw StudioError("Add a project parameter first.") }
        if let program = book.program {
            try verify(program,in:book)
            return program
        }
        let (values,order) = try book.resolved()
        var lines = [String]()
        for v in order {
            var parser = NumericExpression(bytes:Array(v.expression.utf8),values:values,named:true)
            _ = try parser.parse()
            lines.append(prefix+v.name+" = "+parser.rewritten { prefix+$0 })
        }
        return lines.joined(separator:"\n")+"\n"
    }

    static func applying(_ text:String,to book:ParameterBook) throws -> ParameterBook {
        var next = book
        next.program = nil
        next.variables = try read(text,book)
        if text != (try source(next)) { next.program = text }
        return next
    }

    /// Keep the user's comments, whitespace and assignment order on visual
    /// edits. A changed set of names or incompatible ordering regenerates the
    /// canonical source. Undo always keeps the original document.
    static func revising(_ text:String,from old:[DesignVariable],to new:[DesignVariable]) -> String? {
        guard old.map(\.name) == new.map(\.name) else { return nil }
        let book = ParameterBook(variables:new)
        guard let generated = try? source(book) else { return nil }
        var rhs = [String:String]()
        for line in generated.split(separator:"\n") {
            let halves = line.components(separatedBy:" = ")
            guard halves.count == 2 else { return nil }
            rhs[halves[0]] = halves[1].trimmingCharacters(in:.whitespaces)
        }
        let changed = Set(zip(old,new).compactMap { $0 != $1 ? prefix+$1.name : nil })
        let normalized = text.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n")
        let newline = text.contains("\r\n") ? "\r\n" : (text.contains("\r") ? "\r" : "\n")
        let result = normalized.components(separatedBy:"\n").map { line -> String in
            let body = line.prefix { $0 != "#" }
            guard let equal = body.firstIndex(of:"=") else { return line }
            let key = body[..<equal].trimmingCharacters(in:.whitespaces)
            guard changed.contains(key), let formula = rhs[key] else { return line }
            let start = line.index(after:equal)
            let previous = body[start...]
            guard let first = previous.firstIndex(where:{ !$0.isWhitespace }),
                  let last = previous.lastIndex(where:{ !$0.isWhitespace }) else { return line }
            return String(line[..<first])+formula+String(line[line.index(after:last)...])
        }.joined(separator:newline)
        guard (try? read(result,book)) == new else { return nil }
        return result == generated ? nil : result
    }

    static func verify(_ text:String,in book:ParameterBook) throws {
        let stored = try read(text,book)
        try require(stored == book.variables,"Project assignments disagree with parameter formulas. Regenerate the assignment source.")
    }

    private static func read(_ text:String,_ book:ParameterBook) throws -> [DesignVariable] {
        try require(text.utf8.count <= byteLimit,"Limit project code to 96 KiB.")
        try require(!text.utf8.contains(0),"Remove null characters from project code.")
        try require(!book.variables.isEmpty,"Create a variable in Parameters before editing project code.")
        var variables = book.variables
        var seen = [String:Double]()
        let normalized = text.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n")
        for (index,line) in normalized.components(separatedBy:"\n").enumerated() {
            let body = String(line.prefix { $0 != "#" })
            let spaces = CharacterSet(charactersIn:" \t")
            if body.trimmingCharacters(in:spaces).isEmpty { continue }
            do {
                let fields = body.components(separatedBy:"=")
                try require(fields.count == 2 && body.hasPrefix(prefix),"Use one p_name = expression per line.")
                let key = fields[0].trimmingCharacters(in:spaces)
                let name = String(key.dropFirst(prefix.count))
                guard DesignVariable.valid(name), let j = variables.firstIndex(where:{ $0.name == name }) else {
                    throw StudioError("Unknown project parameter. Add or rename fields in Parameters.")
                }
                try require(seen[key] == nil,"Duplicate assignment to "+key+".")
                let expression = fields[1].trimmingCharacters(in:spaces)
                var parser = NumericExpression(bytes:Array(expression.utf8),values:seen,named:true)
                // A 512-byte formula made of single-character names and
                // operators gains at most 512 bytes from its p_ prefixes.
                let value = try parser.parse(limit:1024)
                let raw = parser.rewritten { String($0.dropFirst(prefix.count)) }
                try require(raw.utf8.count <= 512 && abs(value) <= 1e12,"Limit a formula to 512 bytes and a result to ±10¹².")
                if variables[j].expression.trimmingCharacters(in:spaces) != raw {
                    variables[j].expression = raw
                }
                seen[key] = value
            } catch let miss as NumericExpression.Missing {
                throw StudioError("Line \(index+1) · Use an earlier assignment for \(miss.name.prefix(38)).")
            } catch { throw StudioError("Line \(index+1) · "+error.localizedDescription) }
        }
        let missing = variables.map { prefix+$0.name }.filter { seen[$0] == nil }
        try require(missing.isEmpty,"Missing "+missing.prefix(4).joined(separator:", ")+(missing.count>4 ? "…" : "."))
        return variables
    }
}
