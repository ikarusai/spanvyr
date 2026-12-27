import Foundation

/// The field provides the unit. Accept an ungrouped signed decimal in either common notation.
func parseEntry(_ input: String) -> Double? {
    let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard (1...24).contains(s.utf8.count) else { return nil }
    let normalized = s.replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: ",", with: ".")
    let unsigned = normalized.dropFirst(normalized.first == "-" || normalized.first == "+" ? 1 : 0)
    guard unsigned.utf8.allSatisfy({ (48...57).contains($0) || $0 == 46 }),
          let n = Double(normalized), n.isFinite else { return nil }
    return n
}

/// Length editors work in millimetres. Keep generic numerical and formula
/// parsers strict so unit text cannot silently reach a force or stress field.
func parseDimension(_ input:String) -> Double? {
    if let plain = parseEntry(input) { return plain }
    guard input.utf8.count <= 48 else { return nil }
    let s = input.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
    let units:[(String,Double)] = [("mm",1),("cm",10),("m",1000),("in",25.4),("\"",25.4),("″",25.4)]
    guard let (suffix,scale) = units.first(where:{ s.hasSuffix($0.0) }) else { return nil }
    let parts = s.dropLast(suffix.count).split(separator:"/",omittingEmptySubsequences:false)
    guard parts.count <= 2, let n = parseEntry(String(parts[0])) else { return nil }
    let divisor = parts.count == 1 ? 1 : parseEntry(String(parts[1]))
    guard let divisor, divisor > 0 else { return nil }
    let result = n/divisor*scale
    return result.isFinite ? result : nil
}

func millimetres(_ metres: Double, places: Int = 2) -> String { number(metres * 1e3, places: places) + " mm" }
func massLabel(_ kg: Double) -> String { kg < 1 ? magnitude(kg*1000) + " g" : magnitude(kg, places: 3) + " kg" }
func positionLabel(_ v: V3) -> String {
    [v.x,v.y,v.z].map { number($0 * 1000, places: 2) }.joined(separator: ", ") + " mm"
}
