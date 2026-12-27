import Foundation
import simd

struct Checks {
    var count = 0
    var failures = [String]()

    mutating func check(_ condition: Bool, _ label: String, line: Int = #line, file: String = #fileID) {
        count += 1
        if !condition { failures.append("\(file):\(line) · \(label)") }
    }
    mutating func near(_ value: Double, _ reference: Double, _ label: String,
                       absTol: Double = 1e-13, relTol: Double = 1e-9, line: Int = #line, file: String = #fileID) {
        check(abs(value - reference) <= max(absTol, relTol * abs(reference)), "\(label) · got \(value), expected \(reference)", line: line, file: file)
    }
    mutating func rejects<T>(_ label: String, line: Int = #line, file: String = #fileID, _ work: () throws -> T) {
        do { _ = try work(); check(false, "\(label) accepted", line: line, file: file) }
        catch { check(true, label) }
    }
}

@main struct TestMain {
    @MainActor static func main() async {
        do { try await execute() }
        catch {
            print("FAIL ·",error.localizedDescription)
            exit(1)
        }
    }
    @MainActor static func execute() async throws {
        if CommandLine.arguments.contains("--examples") {
            try Fixtures.examples()
            return
        }
        if CommandLine.arguments.contains("--oracle") {
            try writeReferenceTable(URL(fileURLWithPath:"Build/AnalyticalCases.csv"))
            return
        }
        if CommandLine.arguments.contains("--performance") {
            try Benchmarks.run()
            return
        }
        var t = Checks()
        try t.geometryTests()
        try t.documentTests()
        try t.sketchTests()
        try t.beamTests()
        try t.elementTests()
        try t.trussTests()
        try t.studyTests()
        try t.assemblyTests()
        try await t.searchTests()
        try t.notebookTests()
        try t.exportTests()
        try t.tableTests()
        try t.projectionTests()
        try t.pdfTests()
        try t.reportTests()
        try t.studyPDFTests()
        try t.extensionTests()
        try t.lessonTests()
        try await t.outputTests()
        try t.kernelTests()
        try await t.asyncKernelTests()
        try t.renderTests()
        try t.storeTests()
        try t.ideTests()
        try t.reviewTests()
        try t.interoperationTests()
        try t.parameterTests()
        try t.sharedCodeTests()
        try t.envelopeTests()
        try t.fitTests()
        try await t.workbenchTests()
        try t.designStudyTests()
        print("Swift Studio · \(t.count) checks · \(t.failures.count) failed")
        for line in t.failures.prefix(40) { print(line) }
        if !t.failures.isEmpty { exit(1) }
    }
}
