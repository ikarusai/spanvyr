import Foundation

/// Single model-space lightweight polyline. Reject extra entities and implicit unit assumptions.
enum DXF {
    static func profile(_ data:Data) throws -> Sketch {
        guard data.count <= 1024*1024, let text = String(data:data,encoding:.utf8) else { throw StudioError("Use an ASCII DXF under 1 MiB.") }
        var lines = text.replacingOccurrences(of:"\r\n",with:"\n").components(separatedBy:"\n")
        while lines.last == "" { lines.removeLast() }
        try require(lines.count >= 12 && lines.count.isMultiple(of:2),"Incomplete DXF pairs.")
        var section = "", nameNext = false, unitsNext = false, ended = false, entity = false, entities = false
        var factor:Double?, count:Int?, flags:Int?, pending:Double?
        var vertices = [V2]()
        for n in stride(from:0,to:lines.count,by:2) {
            let value = lines[n+1].trimmingCharacters(in:.whitespaces)
            guard !ended, let code = Int(lines[n].trimmingCharacters(in:.whitespaces)) else { throw StudioError("Malformed DXF group.") }
            if code == 999 { continue }
            if nameNext {
                try require(code == 2 && !value.isEmpty,"Expected section name.")
                section = value
                if value == "ENTITIES" { try require(!entities,"Multiple entity sections."); entities = true }
                nameNext = false
                continue
            }
            if unitsNext {
                guard code == 70, let scale = ["1":0.0254,"4":0.001,"6":1.0][value], factor == nil else {
                    throw StudioError("Declare one $INSUNITS value in mm, metres or inches.")
                }
                factor = scale
                unitsNext = false
                continue
            }
            if code == 0 && value == "SECTION" {
                try require(section.isEmpty,"Nested DXF sections.")
                nameNext = true
            } else if code == 0 && value == "ENDSEC" {
                try require(!section.isEmpty,"Missing section.")
                section = ""
            } else if code == 0 && value == "EOF" {
                try require(section.isEmpty,"Unclosed section.")
                ended = true
            } else if section == "HEADER" && code == 9 && value == "$INSUNITS" {
                unitsNext = true
            } else if section == "ENTITIES" {
                if code == 0 {
                    try require(!entity && value == "LWPOLYLINE","Import a single LWPOLYLINE without other entities.")
                    entity = true
                    continue
                }
                try require(entity,"Missing LWPOLYLINE.")
                switch code {
                case 5,6,8,62,100,330,370,420: break // presentation, layer and handles
                case 90:
                    guard count == nil, let c = Int(value), (3...96).contains(c) else { throw StudioError("Use 3–96 vertices.") }
                    count = c
                case 70:
                    try require(flags == nil && (value == "1" || value == "129"),"Close the polyline before import.")
                    flags = Int(value)
                case 10:
                    guard pending == nil, vertices.count<96, let v = Double(value), v.isFinite else { throw StudioError("Invalid X coordinate.") }
                    pending = v
                case 20:
                    guard let x = pending, let y = Double(value), y.isFinite else { throw StudioError("Expected an XY coordinate pair.") }
                    vertices.append(V2(x,y))
                    pending = nil
                case 38,39,40,41,42,43,67,210,220,230:
                    try require(Double(value) == (code == 230 ? 1 : 0),"Use straight zero-width segments at Z = 0 in model space, normal +Z.")
                default: throw StudioError("Unsupported DXF group \(code).")
                }
            }
        }
        guard let factor, ended, flags != nil, pending == nil, count == vertices.count else { throw StudioError("Missing units or incomplete closed profile.") }
        let sketch = Sketch(entities:vertices.indices.map { index in
            let next = (index+1)%vertices.count
            return SketchEntity(kind:.line,start:vertices[index]*factor,end:vertices[next]*factor,joinPrevious:index>0,closesLoop:next==0)
        })
        _ = try sketch.outline()
        return sketch
    }
}
