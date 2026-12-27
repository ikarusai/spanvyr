#if STUDIO_CHECKS
import AppKit

extension EntryCheck {
    /// The runner supplies copies of the packaged examples and a separate recovery directory.
    /// In this suite the test bundle contains no CAD bridge resource.
    static func selfContainedTests(_ store:StudioStore,_ window:NSWindow) async throws {
        try require(!SolidKernel.available && SolidKernel.script == nil,"Expected a copy of the check app without a kernel script")
        let root = folder.appendingPathComponent("Samples")
        func sample(_ title:String) -> URL { root.appendingPathComponent(title+".spanvyr") }
        for name in ["Flexure rig","Angle bracket","Warren bridge","EPQ coupon","Beam fixture","Adjustable gantry","Design review - simulated trials"] {
            store.loadProject(sample(name))
            try require(store.fileURL == sample(name) && store.error == nil && !store.isDirty,"Cannot open "+name)
            let data = try ProjectFile.data(store.project)
            let expected = try Data(contentsOf:sample(name))
            try require(expected == data,"Sample re-encoding "+name)
            let mesh = try store.output.generate(.stl)
            let meshAgain = try store.output.generate(.stl)
            try require(mesh == meshAgain && mesh.count>84,"Deterministic local mesh "+name)
            try require(store.output.issue(.step) == SolidKernel.missing,"Missing STEP indication")
            if name == "Adjustable gantry" {
                let fit = try FitAudit(store.project,store.scene)
                try require(fit.overlaps == 2 && fit.unsupported == 0,"Native interference without optional bridge")
            }
            if name == "EPQ coupon" {
                store.workspace = .simulation
                guard let b = store.beam else { throw StudioError("Missing EPQ study") }
                try require(abs(b.section.inertia*1e12-6655.0/3)<1e-7,"EPQ inertia")
                try require(abs(b.tip*1000-0.601051840721)<1e-9 && abs(b.peakStress/1e6 - 2.479338842975)<1e-9,"EPQ numerical reference")
                try await capture(window,"Coupon")
                print("PASS · 100 × 20 × 11 mm synthetic example · I \(number(b.section.inertia*1e12,places:6)) mm⁴ · tip \(number(b.tip*1e3,places:6)) mm · stress \(number(b.peakStress*1e-6,places:6)) MPa")
            }
        }
        let before = store.project
        store.loadProject(sample("Bearing plate - requires FreeCAD"))
        try require(store.error == SolidKernel.missing,"Unexpected missing CAD error")
        store.error = nil
        try require(store.project==before && store.project.readings.count==4 && store.project.readings.allSatisfy { $0.source == .simulated },
                    "An unsupported file replaced the open document")
        store.workspace = .optimize
        try await waitForSearch(store)
        try require(store.currentSweep?.feasibleCount == 232,"Offline search")
        store.workspace = .documentation
        store.documentTab = .report
        let preview = try await waitForPDF(in:window,contains:"Flexure design review")
        try require(preview.document?.pageCount==4,"Report from packaged example")
        print("PASS · seven projects, native geometry, numerical study, search and report without bridge. CAD-only file failed atomically.")
    }

    static func recoveryTest(_ store:StudioStore) throws {
        let path = folder.appendingPathComponent("Draft.spanvyr")
        let sample = try ProjectFile.load(path)
        try require(store.project == sample && store.project.readings.count==4 && store.fileURL==nil && store.isDirty && store.error==nil,
                    "No detached recovery at launch")
        var asked = false, rejected = false
        do { try store.open(path) { asked = true; return true } }
        catch { rejected = true }
        let stillThere = try ProjectFile.load(path)
        try require(!asked && rejected && stillThere == sample && store.project == sample && store.isDirty && store.fileURL == nil,
                    "Opening the temporary draft as a permanent project could lose recovery")
        print("PASS · Open refused the reserved recovery path before prompting and kept all four simulated trials")
        let fresh = folder.appendingPathComponent("Restored.spanvyr")
        try store.save(to:fresh)
        let restored = try ProjectFile.load(fresh)
        try require(!store.isDirty && restored==sample && !FileManager.default.fileExists(atPath:path.path),"Recovery cleanup")
        print("PASS · native launch recovered a detached project, Save As preserved simulated records and cleared owned recovery")
        store.annotate("New revision")
        store.finish()
        let revision = store.project
        try store.open(fresh) { false }
        try require(store.isDirty && store.project == revision && store.history.canUndo,"Cancel lost the current revision")
        try store.open(fresh) { store.saveProject() }
        let reread = try ProjectFile.load(fresh)
        try require(store.project == revision && reread == revision && !store.isDirty && !store.history.canUndo,
                    "Reopening after Save must use the newly written document")
        print("PASS · cancel preserved an edit and reopening the same path after Save used its final revision")
    }
}
#endif
