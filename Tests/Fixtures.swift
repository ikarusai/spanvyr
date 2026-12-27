import Foundation

enum Fixtures {
    /// Reproducible educational packet. No observations of a physical rig.
    static func review() throws -> Project {
        var project = Example.rig.project()
        project.title = "Flexure design review"
        project.id = UUID(uuidString:"ACBCA2E2-DA5C-41F2-A9A1-B47BA3603000")!
        project.note = "Concept fixture. Applied load is prescribed independently of hanger mass. Trials are simulated."
        let reference = try BeamInput(project.parts[0])
        var alternative = reference
        alternative.size.wall = 0.0015
        project.variants = [
            Variant(id:UUID(uuidString:"ACBCA2E2-DA5C-41F2-A9A1-B47BA3603001")!,name:"Reference section",input:reference),
            Variant(id:UUID(uuidString:"ACBCA2E2-DA5C-41F2-A9A1-B47BA3603002")!,name:"Thin flanges",input:alternative,challenge:.light)
        ]
        project.readings = try Reading.demonstration(reference,specimen:project.parts[0].name)
        // Fixed synthetic inputs keep fixture bytes independent of floating evaluation order.
        // Rounded to 10⁻¹² m from PL³/3EI plus the four teaching offsets in Reading.demonstration.
        // See Tests/review_example.py for a separate derivation from the dimensions in mm.
        let synthetic = [0.000101363395,0.000247726790,0.000353090186,0.000502453581]
        try require(project.readings.count == synthetic.count,"Review trial count")
        for i in project.readings.indices {
            try require(abs(project.readings[i].raw - synthetic[i]) <= 0.5e-12, "Synthetic trial outside reference tolerance")
            project.readings[i].raw = synthetic[i]
            project.readings[i].id = UUID(uuidString:"ACBCA2E2-DA5C-41F2-A9A1-B47BA360301"+String(i))!
        }
        try project.validate()
        return project
    }

    static func projects() throws -> [(String,Project)] {
        try [("Adjustable gantry",Example.gantry.project()),("Beam fixture",Example.fixture.project()),("Flexure rig",Example.rig.project()),("EPQ coupon",Example.coupon.project()),
             ("Warren bridge",Example.bridge.project()),("Bearing plate - requires FreeCAD",Example.flange.project()),
             ("Angle bracket",Example.bracket.project()),("Design review - simulated trials",review())]
    }

    static func examples() throws {
        let directory = URL(fileURLWithPath:"Examples",isDirectory:true)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        for (name,project) in try projects() {
            let url = directory.appendingPathComponent(name+".spanvyr")
            let bytes = try ProjectFile.data(project)
            if FileManager.default.fileExists(atPath:url.path) {
                let current = try Data(contentsOf:url)
                try require(current == bytes,"Example \(name) was edited. Preserve the edited file before regenerating fixtures.")
            } else { try ProjectFile.save(project,to:url) }
            let reopened = try ProjectFile.load(url)
            try require(reopened == project,"Example round trip failed.")
            print("PASS ·",name,"·",bytes.count,"bytes")
        }
    }
}
