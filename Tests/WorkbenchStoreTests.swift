import Foundation

extension Checks {
    @MainActor mutating func workbenchTests() async throws {
        let messages = ["PASS 1","Error","pass 2"]
        check(consoleLines(messages," PASS  ") == ["pass 2","PASS 1"],"console filter, trimmed and folded")
        check(consoleLines(messages,"") == Array(messages.reversed()),"console reverse order")
        check(consoleLines(messages,"zero").isEmpty,"empty console search result")
        let original = Example.gantry.project()
        let s = StudioStore(initial:original)
        let markdown = try Verification(original,s.scene).markdown
        check(markdown.contains("Project parameter") && markdown.contains("rail&#95;width") && markdown.contains("Local Z")
              && markdown.contains("Centre lift") && markdown.contains("factor 1.25"),"shared inputs, local offsets and loads in Markdown")
        let id = try checked(s.selection)
        s.search = "  GUIDE  "
        s.partFilter = .linked
        check(s.filteredParts.count == 2,"group-linked cross filter")
        s.search = "guide123"
        check(s.filteredParts.isEmpty,"substring must be complete")
        s.search = ""
        s.partFilter = .beams
        check(s.filteredParts.map(\.id) == [id],"study filter")
        s.partFilter = .locked
        s.toggleLock(id)
        check(s.filteredParts.map(\.id) == [id],"locked filter")
        s.undo()
        s.toggleVisibility(id)
        s.partFilter = .hidden
        check(s.filteredParts.map(\.id) == [id] && !s.canIsolate,"hidden and isolation")
        s.undo()
        check(s.filteredParts.isEmpty && s.canIsolate,"undo visibility")
        s.partFilter = .visible
        check(s.filteredParts.count == 21,"visible list")
        let full = s.camera
        s.toggleIsolation()
        check(s.displayed.visible.count == 1 && s.scene.production.count == 21 && s.project == original,"isolation is temporary")
        s.editPart("New height") { $0.size.height = 0.021 }
        check(s.displayed.body(id)?.part.size.height == 0.021,"isolated body regenerates")
        s.undo()
        s.toggleIsolation()
        check(s.camera == full && s.displayed.visible.count == 21,"restore camera and geometry")
        s.toggleIsolation()
        s.select(original.parts[1].id)
        check(s.isolation == nil && s.camera == full,"clear isolation on selection")
        s.select(id)
        s.preset(.front)
        let facing = s.camera
        check(s.saveView(" Elevation "),"save camera")
        s.camera.orbit(V2(24,27))
        check(s.camera != facing,"different lens")
        let saved = s.project
        s.restoreView(try checked(s.savedViews.first))
        check(s.camera == facing && s.savedViews.first?.name == "Elevation","restore named view")
        check(s.project == saved && s.selection == id && s.displayed.visible.count == 21,"restore leaves project, selection and visibility unchanged")
        s.undo()
        check(s.project == original,"restore does not create undo history")
        s.redo()
        check(s.project == saved,"redo named view")
        check(!s.saveView("Elevation"),"duplicate view")
        s.error = nil
        s.camera.perspective = true
        check(s.saveView("Elevation",replacing:true),"update camera")
        check(try ProjectFile.decode(ProjectFile.data(s.project)).views?.first?.camera == s.camera,"persist camera")
        s.deleteView("Elevation")
        check(s.project.views == nil,"remove last named view")
        s.undo()
        check(s.savedViews.count == 1,"undo view deletion")
        try s.replace(original)
        check(s.search.isEmpty && s.partFilter == .all && s.savedViews.isEmpty,"reset filters and views")
        let current = original.parts[0]
        var p = current
        p.size.length = 0.33
        rejects("live edits respect links") { try s.applyingCode(ParameterCode.source(p),to:current) }
        let prop = Proposal(revision:try original.revision,part:id,field:"length_mm",value:360)
        rejects("proposals cannot edit linked dimensions") { try prop.preview(in:original) }
        s.workspace = .parameters
        s.setVariable("span","340")
        check(s.selected?.size.length == 0.34,"live graph update")
        s.undo()
        check(s.project == original,"undo graph")
        s.workspace = .cases
        s.addCase()
        check(s.activeCase == "Case 1" && s.selected?.scenarios.count == 3,"duplicate load")
        s.updateLoad("Case 1") { $0.name = "Lift high"; $0.factor = 2 }
        check(s.selectedLoad?.effective.force == 60,"factored duplicate")
        let diff = try RevisionDiff(original,s.project,s.scene)
        check(diff.rows.first?.details.contains { $0.contains("Lift high") } == true,"case appears in revision diff")
        s.updateLoad("Lift high") { $0.factor = -1 }
        check(s.error != nil && s.selectedLoad?.factor == 2,"invalid factored load retained")
        s.error = nil
        s.showCaseInStudy()
        check(s.studying && s.beam?.load.force == 60 && s.selected?.scenarios.last?.load.force == 30,"promotion and backup")
        s.undo()
        check(s.beam?.load.force == 30,"undo promotion")
        s.workspace = .cases
        s.deleteCase("Lift high")
        check(s.project == original,"deleting duplicate restored model")
        s.workspace = .contacts
        s.inspectFit()
        s.inspectionOptions.minimum_mm = 1
        check(s.inspectionID == nil && s.inspected == nil,"inspection cancels on minimum change")
        s.inspectionOptions.minimum_mm = 0
        s.inspectFit()
        for _ in 0..<200 where s.inspectionID != nil { try await Task.sleep(for:.milliseconds(10)) }
        let audit = try checked(s.inspected)
        check(audit.overlaps == 2 && s.activePair?.kind == .overlap,"current contact report")
        s.selectPair(s.activePair,isolate:true)
        check(s.displayed.visible.count == 2 && s.scene.production.count == 21 && s.pairOnly,"isolated pair retains full scene")
        s.applyPreset("Workshop")
        check(s.inspected == nil && s.inspectionScene == nil && !s.pairOnly,"geometry edit invalidates inspection")
        s.inspectFit()
        s.workspace = .design
        try await Task.sleep(for:.milliseconds(60))
        check(s.inspected == nil && s.inspectionID == nil && s.displayed.visible.count == 21,"leaving rejects late completion")
        check(s.error == nil && s.project.version == 3,"model unchanged by inspection")
        try s.replace(original)
        s.workspace = .matrix
        let lab = s.lab
        lab.run(s.project,s.scene)
        lab.clear()
        try await Task.sleep(for:.milliseconds(40))
        check(!lab.running && lab.result == nil,"cancellation rejects late study result")
        lab.run(s.project,s.scene)
        for _ in 0..<200 where lab.running { try await Task.sleep(for:.milliseconds(10)) }
        check(lab.active?.input.label == "Workshop" && lab.completed == 3 && s.project == original,"independent study and best sample")
        lab.plan.minimum_mm = 0.2
        check(lab.result == nil,"invalidate changed study settings")
        lab.plan.minimum_mm = 0
        lab.run(s.project,s.scene)
        s.setVariable("span","317")
        try await Task.sleep(for:.milliseconds(60))
        check(lab.result == nil && !lab.running,"edit invalidates study")
        s.undo()
        lab.run(s.project,s.scene)
        for _ in 0..<200 where lab.running { try await Task.sleep(for:.milliseconds(10)) }
        s.applyDesignPoint()
        check(s.workspace == .verify && s.book.matches(s.book.presets[1]),"apply workshop")
        s.undo()
        check(s.project == original && s.error == nil,"study applies in one transaction")
    }
}
