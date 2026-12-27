import Foundation

func fixed(_ n: Double, _ places: Int) -> String {
    // Compensate for a handful of binary ULPs at decimal half steps.
    // For example, converting 1.875 MPa through SI can yield 1.8749999999999998.
    let scale = pow(10, Double(places))
    let absolute = abs(n) * scale
    let rounded = (absolute + min(1e-9, 4 * absolute.ulp)).rounded() / scale
    return String(format: "%.*f", places, n < 0 ? -rounded : rounded)
}

func number(_ n: Double, places: Int = 4) -> String {
    var text = fixed(n, places)
    if text.contains(".") {
        while text.last == "0" { text.removeLast() }
        if text.last == "." { text.removeLast() }
    }
    return text == "-0" ? "0" : text
}

/// Keep very small nonzero changes distinguishable from a released load.
func magnitude(_ n: Double, places: Int = 2) -> String {
    guard n.isFinite else { return "—" }
    if n == 0 { return "0" }
    if abs(n) >= 100_000 || abs(n) < 0.001 { return String(format: "%.2g", n) }
    let firstDigit = Int(floor(log10(abs(n))))
    return fixed(n, max(min(places, 4 - firstDigit), 1 - firstDigit, 0))
}

func displaySigned(_ n: Double, places: Int = 2) -> String {
    n == 0 ? "0" : (n < 0 ? "−" : "+") + magnitude(abs(n), places: places)
}

/// Keep ordinary SI conversions clean without hiding a nonzero load or rounding a
/// force near a support onto that support. Expand small values to an editable decimal.
/// A value imported outside the editor's 24-byte range retains its scientific display.
func entryLabel(_ n:Double) -> String {
    guard n.isFinite else { return "—" }
    if n == 0 { return "0" }
    let compact = number(n, places:9)
    if let v = Double(compact), v != 0, abs(v-n) <= 32*n.ulp, v != 100 || n == 100 { return compact }
    let raw = String(n)
    guard let idx = raw.firstIndex(of:"e"), let exponent = Int(raw[raw.index(after:idx)...]), exponent < 0 else {
        return raw
    }
    let minus = n < 0 ? "-" : ""
    let digits = raw[..<idx].filter { $0 != "." && $0 != "-" }
    let slots = 23 - minus.utf8.count
    guard -exponent <= slots else { return raw }
    let fraction = String(repeating:"0",count:-exponent-1)+digits
    let zero = fraction.count < slots ? "0" : ""
    if fraction.count <= slots { return minus+zero+"."+fraction }
    // A long fraction can arise from converting an accepted dimension to SI and back.
    let rounded = number(abs(n),places:slots)
    return minus + String(rounded.dropFirst())
}

/// Use concise scientific notation if fixed places alone would report a released load.
func loadLabel(_ n:Double) -> String {
    let label = number(n)
    return n != 0 && label == "0" ? magnitude(n) : label
}
