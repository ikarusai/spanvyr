import Foundation

enum ReadingSource: String, CaseIterable, Codable, Identifiable, Sendable {
    case manual, simulated
    var id: Self { self }
    var title: String { self == .manual ? "Manual" : "Simulated" }
}

/// All lengths are metres. The symmetric bound is supplied in calibrated units.
/// The bound does not include model uncertainty or imply a confidence level.
struct Instrument: Equatable, Codable, Sendable {
    var zero: Double
    var gain: Double
    var bound: Double

    func validate() throws {
        try require((-10...10).contains(zero),"Enter a gauge zero within ±10,000 mm.")
        try require((1e-6...1e6).contains(gain),"Calibration gain must be positive, between 0.000001 and 1,000,000.")
        try require((0...10).contains(bound),"Enter a calibrated uncertainty from 0 to 10,000 mm.")
    }
    func calibrate(_ raw:Double) -> Double { (raw-zero)*gain }
}

/// A saved observation owns its physical inputs. Deleting or revising a component cannot silently change its prediction.
struct Reading: Identifiable, Equatable, Codable, Sendable {
    var id = UUID()
    var name: String
    var source: ReadingSource
    var specimen: String
    var input: BeamInput
    var station: Double
    var raw: Double
    var instrument: Instrument
    var originalRow: String?
    var calibrated: Double { instrument.calibrate(raw) }

    func validate() throws {
        try validateText(name,"Trial label")
        if let originalRow { try validateText(originalRow,"Original row",max:512) }
        try validateText(specimen,"Specimen")
        try input.validate()
        try instrument.validate()
        try require((0...1).contains(station),"Station must be between 0 and 100% of the span.")
        try require((-10...10).contains(raw),"Enter a signed gauge value within ±10,000 mm.")
        try require(abs(calibrated) <= 100,"Calibrated result exceeds 100 m. Check the gauge units and gain.")
    }

    func result() throws -> TrialResult {
        try validate()
        let beam = try BeamSolution(input)
        let x = station*beam.span
        let prediction = beam.at(x).displacement
        return TrialResult(reading:self,beam:beam,location:x,
                           difference:MeasurementDifference(predicted:prediction,calibrated:calibrated,bound:instrument.bound))
    }

    /// Explicit deterministic teaching series. Loads and fixture name are copied from the selected input.
    static func demonstration(_ input:BeamInput, specimen:String) throws -> [Reading] {
        let base = try BeamSolution(input)
        try require(base.peakDisplacement>0,"Add a bending load in Simulation before generating an example.")
        let fraction = base.bendLocation / base.span
        let offsets = [-0.018,0.009,-0.005,0.025]
        return try offsets.enumerated().map { k, delta in
            let scale = Double(k+1)/4
            var design = input
            design.load.force *= scale
            design.load.couple *= scale
            design.load.distributed *= scale
            let value = try BeamSolution(design).at(fraction*base.span).displacement
            let item = Reading(name:"Example \(Int(scale*100))%",source:.simulated,specimen:specimen,
                               input:design,station:fraction,raw:value+delta/1000,
                               instrument:Instrument(zero:0,gain:1,bound:0.00001))
            try item.validate()
            return item
        }
    }
}

struct MeasurementDifference: Equatable, Sendable {
    let predicted, calibrated, bound: Double
    var residual: Double { calibrated - predicted }
    var percent: Double? {
        guard predicted != 0 else { return nil }
        let value = abs(residual / predicted)*100
        return value.isFinite ? value : nil
    }
    var compatible: Bool {
        guard bound>0 else { return residual == 0 }
        let roundoff = 4*max(abs(predicted).ulp,abs(calibrated).ulp,bound.ulp)
        return abs(residual) <= bound+roundoff
    }
}

struct TrialResult: Identifiable, Sendable {
    let reading: Reading
    let beam: BeamSolution
    let location: Double
    let difference: MeasurementDifference
    var id: UUID { reading.id }
}

/// Keep raw text separate from the project. A blank field cannot create a zero reading.
struct ReadingDraft: Equatable, Sendable {
    var name = ""
    var position = "100"
    var raw = ""
    var zero = "0"
    var gain = "1"
    var bound = ""

    func reading(for input:BeamInput, specimen:String, index:Int) throws -> Reading {
        guard let x = parseEntry(position), let r = parseEntry(raw), let z = parseEntry(zero),
              let k = parseEntry(gain), let u = parseEntry(bound) else {
            throw StudioError("Complete all five numeric fields with signed decimal values.")
        }
        let title = name.trimmingCharacters(in:.whitespacesAndNewlines)
        let item = Reading(name:title.isEmpty ? "Trial \(index)" : title,source:.manual,specimen:specimen,
                           input:input,station:x/100,raw:r/1000,instrument:Instrument(zero:z/1000,gain:k,bound:u/1000))
        try item.validate()
        return item
    }
}
