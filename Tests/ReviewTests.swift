import Foundation

extension Checks {
    mutating func reviewTests() throws {
        let fixture = Example.fixture.project()
        var changed = fixture
        changed.parts[0].size.wall = 0.0015
        let revised = try Scene.evaluate(changed)
        let diff = try RevisionDiff(fixture,changed,revised)
        check(diff.rows.count == 1 && diff.rows[0].details.contains { $0.contains("peak") },"comparable load case")
        changed.parts[0].load = BeamCase(force:9)
        let other = try RevisionDiff(fixture,changed,Scene.evaluate(changed))
        check(other.rows[0].details.contains { $0.contains("excluded") },"different assumptions")
        let blank = Example.blank.project()
        check(try RevisionDiff(blank,changed,revised).rows.allSatisfy { $0.change == "Added" },"added geometry")
        check(try RevisionDiff(changed,blank,Scene()).rows.allSatisfy { $0.change == "Removed" },"removed geometry")
        let beam = fixture.parts[0]
        var spec = SearchSpec()
        spec.materials = [.pla,.aluminium]
        let grid = try Sweep(BeamInput(beam),spec)
        check(grid.candidates.count == 5850 && Set(grid.candidates.map { $0.beam.input.material }).count == 2,"material grid")
        var mixed = SearchSpec()
        mixed.profile = .box
        mixed.width = SweepAxis(min:0.006,max:0.012,step:0.006)
        mixed.height = SweepAxis(min:0.01,max:0.01,step:0.001)
        mixed.wall = SweepAxis(min:0.004,max:0.004,step:0.001)
        let limited = try Sweep(BeamInput(beam),mixed)
        let table = String(decoding:try Tables.sweep(limited),as:UTF8.self)
        check(limited.invalid == 1 && limited.candidates.count == 1 && table.contains("Invalid section geometry"),"export rejected geometry without results")
        spec.materials = [.pla,.pla]
        rejects("duplicate materials") { try spec.validate() }
        spec.materials = Material.library
        rejects("excessive material grid") { try spec.validate() }
        func csv(_ text:String) throws -> [Reading] {
            try MeasurementCSV.parse(Data((MeasurementCSV.header+"\r\n"+text+"\r\n").utf8),specimen:beam,source:.simulated)
        }
        let raw = "240,1.4100,0.010,1,0.02"
        let sample = try csv(raw)
        near(sample[0].calibrated,0.0014,"measurement calibration")
        check(sample[0].originalRow == raw && sample[0].source == .simulated,"raw precision and provenance")
        for bad in ["240,abc,100,0.5,0","-10,50,0,1.2,5","240,200,100,-0.1,0","240,200,100,0,0","240,200,100,1.0,-0.1","241,1,0,1,0","0,nan,0,1,0","0,1,2,3","0,1,2,3,4,5"] {
            rejects("invalid CSV "+bad) { try csv(raw+"\n"+bad) }
        }
        if FileManager.default.fileExists(atPath:".git") {
            let path = URL(fileURLWithPath:"Examples/Beam fixture.spanvyr")
            let git = try GitFile(path)
            if let first = git.commits.first {
                let project = try git.project(at:first)
                check(project.title == fixture.title,"Git blob lookup")
                rejects("Git revision must be listed") { try git.project(at:"HEAD") }
            }
        }
    }
}
