#if STUDIO_CHECKS
import AppKit

extension EntryCheck {
    static func editShared(_ store:StudioStore,_ window:NSWindow) async throws {
        let original = store.project
        try await activate("Code",in:window)
        guard let host = window.contentView, let editor = sourceView(host), editor.shared,
              window.makeFirstResponder(editor) else { throw StudioError("Expected live project source") }
        let source = editor.string
        try require(source.contains("p_span = 320") && source.contains("p_half = p_span / 2"),"Dependencies in project source")
        let invalid = source.replacingOccurrences(of:"320",with:"p_half * 2")
        try await type(invalid,in:window)
        try require(store.project == original && editor.string == invalid && store.error == nil,"Invalid project draft must stay isolated")
        try await capture(window,"SharedDiagnostic")
        let annotated = "# dimensions in mm\n"+source.replacingOccurrences(of:"p_span = 320",with:"p_span = 340")
        let partial = annotated.replacingOccurrences(of:"p_half = p_span",with:"p_half = p_sp")
        try await type(partial,in:window)
        let mark = (partial as NSString).range(of:"p_half = p_sp")
        try require(mark.location != NSNotFound && store.project == original,"Incomplete reference keeps the previous model")
        editor.setSelectedRange(NSRange(location:NSMaxRange(mark),length:0))
        try await key(window,48,"\t")
        try await pause(790)
        try require(editor.string == annotated && store.book.program == annotated && store.selected?.size.length == 0.34 &&
                    store.project.parts[1].pose.origin.x == -0.17,"Autocomplete and rebuild from project code")
        try await capture(window,"SharedCode")
        try await activate("Component code",in:window)
        try require(sourceView(host)?.string.contains("part.length_mm = 340") == true,"Component source reflects the graph")
        try await activate("Project code",in:window)
        try require(sourceView(host)?.string == annotated,"Preserve project source on scope change")
        try await activate("Hide code console",in:window)
        try await activate("Show code console",in:window)
        try await activate("Undo",in:window)
        try require(store.project == original && sourceView(host)?.string == source,"One shared undo restores the whole assembly")
        try await sharedEvidence(store,window,source)
        try await activate("Design",in:window)
        print("PASS · native shared Python source, diagnostics, Tab, scope switching and atomic undo")
    }

    static func sharedEvidence(_ store:StudioStore,_ window:NSWindow,_ source:String) async throws {
        let initial = store.project
        let proposal = Proposal(revision:try initial.revision,part:initial.parts[0].id,field:"height_mm",value:21)
        _ = try proposal.preview(in:initial)
        let revision = source.replacingOccurrences(of:"p_running_gap = -1",with:"p_running_gap = 1.5  # guide clearance in mm")
        let short = revision.replacingOccurrences(of:"p_span = 320",with:"p_span = 190")
        func record(_ name:String,_ expected:String) async throws {
            try await shortcut(window,"r",code:15)
            let report = try Verification(store.project,store.scene)
            try require(store.workspace == .verify && report.status == expected,"Native result for "+name)
            let path = folder.appendingPathComponent("Parity-"+name)
            try ProjectFile.data(store.project).write(to:path.appendingPathExtension("model.json"))
            try store.checkReport(markdown:false).write(to:path.appendingPathExtension("json"))
            try store.checkReport(markdown:true).write(to:path.appendingPathExtension("txt"))
            try SharedCode.source(store.book).write(to:path.appendingPathExtension("source.txt"),atomically:true,encoding:.utf8)
            if expected != "FAIL" { try await capture(window,"Code"+name.capitalized) }
            try await activate("Code",in:window)
            print("PASS · native report \(report.status) · \(report.revision)")
        }
        func edit(_ text:String) async throws {
            guard let root = window.contentView, let view = sourceView(root), view.shared, window.makeFirstResponder(view) else {
                throw StudioError("Cannot focus shared assignments")
            }
            try await type(text,in:window)
            try await pause(760)
            try require(view.string == text && store.book.program == text,"Source was not committed")
        }
        try await record("initial","FAIL")
        try await edit(revision)
        let accepted = store.project
        var stale = false
        do { _ = try proposal.preview(in:accepted) }
        catch { stale = error.localizedDescription.contains("stale") }
        try require(stale && store.project == accepted,"Original proposal must be stale after the shared edit")
        try await capture(window,"CodeGap")
        try await activate("Undo",in:window)
        try require(store.project == initial,"Undo restores the failing revision")
        try await activate("Redo",in:window)
        try require(store.project == accepted,"Redo restores the exact passing revision")
        try await record("clear","PASS")
        try await edit(short)
        try await record("short","UNSUPPORTED")
        try await activate("Undo",in:window)
        try require(store.project == accepted,"Undo unsupported revision")
        let save = folder.appendingPathComponent("Commented.spanvyr")
        try store.save(to:save)
        try store.replace(Example.blank.project())
        try store.open(save)
        let saved = try SharedCode.source(store.book)
        try require(saved == revision && store.project == accepted && !store.isDirty,"Source comments, fields and identifiers after reopen")
        try store.replace(initial)
        try await pause(350)
        print("PASS · native shared edit, stale proposal rejection, undo, redo and annotated save/reopen")
    }

    static func projectTools(_ store:StudioStore,_ window:NSWindow) async throws {
        let source = store.project
        try await shortcut(window,"B",code:11,flags:[.command,.shift])
        guard let sheet = window.attachedSheet else { throw StudioError("Save view sheet missing") }
        try await activate("Save view",in:sheet)
        try await pause(360)
        try require(store.savedViews.count == 1 && store.savedViews.first?.camera == store.camera,"View shortcut and camera persistence")
        try await activate("Undo",in:window)
        try require(store.project == source,"Undo saved view")
        try await activate("Console",in:window)
        store.record("Guide A · gap 1.5 mm")
        store.record("Computed reactions")
        try await activate("Search console",in:window,role:"AXTextField",editor:true)
        try await type("guide a",in:window)
        let filtered = try controls(window,save:"Console")
        try require(filtered.contains { $0.value == "Guide A · gap 1.5 mm" } &&
                    !filtered.contains { $0.value.contains("Computed reactions") },"Only the matching log line remains")
        try await activate("Clear console search",in:window)
        let restored = try controls(window)
        try require(restored.contains { $0.value.contains("Computed reactions") },"Clearing search restores all entries")
        try await activate("Clear console",in:window)
        try require(store.log.isEmpty,"Empty the console")
        try await activate("Properties",in:window)
        let isolated = NSPasteboard.withUniqueName()
        defer { isolated.releaseGlobally() }
        let text = try Verification(source,store.scene).markdown
        store.copyText(text,description:"checks",pasteboard:isolated)
        try require(isolated.string(forType:.string) == text,"Markdown clipboard round trip")
        store.message = nil
        print("PASS · saved camera, filtered console and Markdown copy on a private pasteboard")
    }

    static func checkTools(_ store:StudioStore,_ window:NSWindow) async throws {
        let source = store.project
        try await activate("Issues only",in:window)
        let nodes = try controls(window,save:"Issues")
        try require(!nodes.contains { $0.name.hasPrefix("Inspect check ") } &&
                    nodes.contains { $0.row.contains("All checks passed.") },"Filter all passing checks")
        try await activate("Issues only",in:window)
        try await activate("Inspect check Guide clearance",in:window)
        try await editNumber("Tolerance in millimetres","0.02",in:window)
        try require(store.project.requirements?.first?.tolerance == 0.02,"Set a measurement tolerance")
        try await editNumber("Requirement name","Front gap",in:window)
        try require(store.project.requirements?.first?.id == "Front gap","Give the check a new name")
        try await activate("Undo",in:window)
        try await activate("Undo",in:window)
        try require(store.project == source,"Undo name and tolerance")
        print("PASS · filter and edit engineering checks")
    }

    static func waitForStudy(_ store:StudioStore) async throws {
        for _ in 0..<150 {
            if let message = store.lab.problem { throw StudioError(message) }
            if store.lab.result != nil { return }
            try await pause(70)
        }
        throw StudioError("Design study did not finish")
    }
    static func waitForInspection(_ store:StudioStore) async throws -> FitAudit {
        for _ in 0..<125 {
            if let problem = store.inspectionProblem { throw StudioError(problem) }
            if let report = store.inspected { return report }
            try await pause(80)
        }
        throw StudioError("Inspection did not finish")
    }
    static func workbench(_ store:StudioStore,_ window:NSWindow) async throws {
        let gantry = Example.gantry.project()
        try store.replace(gantry)
        store.theme = .light
        try await capture(window,"Gantry")
        try await projectTools(store,window)
        try await editShared(store,window)
        try await activate("Isolate selection",in:window)
        try require(store.displayed.visible.count == 1 && store.scene.production.count == 21,"Isolation should leave production unchanged")
        try await activate("Exit isolation",in:window)
        try await editNumber("Height in millimetres","1/4 in",in:window)
        try require(abs((store.selected?.size.height ?? 0)-0.00635) < 1e-12,"Typed inches did not convert to SI")
        try await activate("Undo",in:window)
        try require(store.project == gantry,"Undo a mixed-unit edit")
        try await activate("Edit linked Length",in:window)
        try require(store.workspace == .parameters,"Driven part navigation")
        try await capture(window,"Parameters")
        try await editNumber("Formula for span","320 + 40",in:window)
        try require(store.selected?.size.length == 0.36,"Parameter edit failed")
        try require(abs((store.project.parts[1].pose.origin.x)+0.18)<1e-12,"Dependent stand failed to move")
        try await activate("Undo",in:window)
        try require(store.project == gantry,"One undo for every linked target")
        try await activate("Compare configurations",in:window)
        try await waitForStudy(store)
        try require(store.lab.active?.input.label == "Workshop" && store.lab.result?.passing == 1,"Rank saved designs")
        try await capture(window,"Configurations")
        try await activate("Inspect sample Long span",in:window)
        try require(store.lab.active?.status == "FAIL" && store.project == gantry,"Inspect failing alternative")
        try await activate("Inspect sample Workshop",in:window)
        try await activate("Apply sample",in:window)
        try require(store.workspace == .verify && store.book.matches(store.book.presets[1]),"Apply passing configuration")
        try await activate("Undo",in:window)
        try require(store.project == gantry,"Undo study choice")
        try await activate("Interference",in:window)
        let tight = try await waitForInspection(store)
        try require(tight.overlaps == 2 && tight.pairs.count == 210,"Inspect all gantry pairs")
        try await capture(window,"Clashes")
        try await activate("Section detail",in:window)
        try await pause(340)
        guard let detail = window.attachedSheet else { throw StudioError("Section sheet missing") }
        try await capture(detail,"GuideSection")
        try await activate("Close section",in:detail)
        try await pause(340)
        try await activate("Isolate pair",in:window)
        try require(store.pairOnly && store.displayed.visible.count == 2,"Pair isolation")
        try await capture(window,"Isolated")
        let png = try store.viewportPNG(size:V2(800,450),dark:false)
        guard let image = NSBitmapImageRep(data:png) else { throw StudioError("PNG decode") }
        try require(image.pixelsWide == 2000 && image.pixelsHigh == 1125 && png.count > 18000,"Rendered PNG dimensions")
        try png.write(to:folder.appendingPathComponent("Fit-render.png"))
        try await activate("Parameters",in:window)
        try await activate("Apply Workshop",in:window)
        try require(store.inspected == nil && store.book.matches(store.book.presets[1]),"Apply configuration")
        try await capture(window,"Workshop")
        let corrected = store.project
        try await activate("Design study",in:window)
        store.lab.choose(store.book.variables.first { $0.name == "span" })
        store.lab.plan.samples = 5
        try await pause()
        try await editNumber("From","300",in:window)
        try await editNumber("Through","340",in:window)
        try await activate("Run study",in:window)
        try await waitForStudy(store)
        try require(store.lab.result?.passing == 3 && store.lab.active?.input.value == 300,"Range ranking")
        try await capture(window,"SpanStudy")
        try await activate("Passing only",in:window)
        try require(store.lab.passingOnly && store.project == corrected,"Filter without mutation")
        try await activate("Interference",in:window)
        let clear = try await waitForInspection(store)
        try require(clear.status == "PASS" && clear.overlaps == 0,"Workshop must remove both guide conflicts")
        try await capture(window,"Clearance")
        try await editNumber("Minimum gap in millimetres","0.2 cm",in:window)
        try require(store.inspected == nil && store.inspectionOptions.minimum_mm == 2,"Clear stale inspection")
        try await activate("Run inspection",in:window)
        let gap = try await waitForInspection(store)
        try require(gap.insufficient > 0 && gap.overlaps == 0,"Positive minimum flags contacts")
        try await activate("Checks",in:window)
        let workshopResult = try Verification(store.project,store.scene)
        try require(workshopResult.status == "PASS","Corrected requirements")
        try await capture(window,"GantryChecks")
        try await checkTools(store,window)
        try await activate("Simulation",in:window)
        try await activate("Load cases",in:window)
        try await activate("Inspect peak Travel",in:window)
        try require(store.activeCase == "Centre lift" && abs(store.probe-0.5)<1e-10,"Probe critical station")
        try await capture(window,"Envelope")
        try await editNumber("Load factor multiplier","1.5",in:window)
        try require(store.selectedLoad?.effective.force == 60,"Apply factor")
        try await activate("Make primary",in:window)
        try require(store.studying && store.beam?.load.force == 60,"Promote factored load")
        try await activate("Undo",in:window)
        try await activate("Undo",in:window)
        try require(store.project == corrected,"Undo case and factor")
        try await activate("Load cases",in:window)
        try await activate("Duplicate case",in:window)
        try require(store.activeCase == "Case 1" && store.selected?.scenarios.count == 3,"New load case")
        try await editNumber("Case name","Uplift",in:window)
        try await editNumber("Point force in newtons","-30",in:window)
        try require(store.selectedLoad?.effective.force == -30 && store.activeCase == "Uplift","Negative load")
        try await capture(window,"Uplift")
        try await activate("Remove case",in:window)
        try require(store.project == corrected,"Remove case")
        store.theme = .dark
        try await activate("Inspect peak Stress",in:window)
        try await capture(window,"EnvelopeDark")
        store.theme = .light
        try await activate("Design",in:window)
        store.partFilter = .beams
        try await capture(window,"Filters")
        try await activate("Clear component filter",in:window)
        try require(store.filteredParts.count == 21,"Clear filter")
        try await activate("Parameters",in:window)
        try await activate("Apply Long span",in:window)
        try await activate("Run checks",in:window)
        let long = try Verification(store.project,store.scene)
        try require(long.status == "FAIL" && long.results.filter({ $0.status == "FAIL" }).count == 3,"Long span failure")
        try await capture(window,"LongSpan")
        try await activate("Undo",in:window)
        try require(store.project == corrected && store.error == nil,"Restore workshop")
        let path = folder.appendingPathComponent("workshop.spanvyr")
        try store.save(to:path)
        try store.replace(Example.blank.project())
        try store.open(path)
        try require(store.project == corrected && store.project.version == 3 && !store.isDirty,"Reload format 3")
        print("PASS · native entry, workbench · mixed units, links, 210 pairs, PNG, cases, undo, workshop and long span")
    }
}
#endif
