import Foundation

enum MeasurementCSV {
    static let header = "station_mm,raw_mm,zero_mm,gain,uncertainty_mm"
    static func parse(_ data: Data, specimen: Part, source: ReadingSource) throws -> [Reading] {
        guard data.count <= 128*1024, let text = String(data:data,encoding:.utf8) else {
            throw StudioError("Select a UTF-8 measurement table up to 128 KiB.")
        }
        let input = try BeamInput(specimen)
        let lines = text.split(whereSeparator: \.isNewline)
        try require(lines.first.map(String.init) == header && (2...251).contains(lines.count),
                    "Use 1–250 numeric rows with the header "+header)
        return try lines.dropFirst().enumerated().map { i, raw in
            let fields = raw.split(separator:",",omittingEmptySubsequences:false)
            let values = fields.compactMap { Double($0.trimmingCharacters(in:.whitespaces)) }
            try require(fields.count == 5 && values.count == 5 && values.allSatisfy(\.isFinite),"Expected five finite values in row \(i+2).")
            let row = Reading(name:"CSV \(i+1)",source:source,specimen:specimen.name,input:input,
                              station:values[0]/1000/input.size.length,raw:values[1]/1000,
                              instrument:Instrument(zero:values[2]/1000,gain:values[3],bound:values[4]/1000),
                              originalRow:String(raw))
            try row.validate()
            return row
        }
    }
}
