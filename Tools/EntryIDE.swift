#if STUDIO_CHECKS
import AppKit

extension EntryCheck {
    static func sourceView(_ root:NSView) -> ParameterTextView? {
        if let editor = root as? ParameterTextView { return editor }
        for v in root.subviews { if let editor = sourceView(v) { return editor } }
        return nil
    }
    static func ideFlow(_ store: StudioStore, _ window:NSWindow) async throws {
        let fixture = Example.fixture.project()
        try store.replace(fixture)
        store.theme = .light
        try await capture(window,"Fixture")
        try await activate("Verify",in:window)
        try await activate("Run checks",in:window)
        let before = try Verification(store.project,store.scene)
        try require(before.status == "FAIL" && before.results.filter { $0.status == "FAIL" }.count == 1,"Initial failure")
        try await capture(window,"Fail")
        if let beam = store.beam { store.saveVariant(beam.input) }
        try await activate("Code",in:window)
        try await capture(window,"Code")
        guard let host = window.contentView, let editor = sourceView(host), window.makeFirstResponder(editor) else { throw StudioError("No code editor") }
        let first = editor.string
        let bad = first.replacingOccurrences(of:"wall_mm = 1",with:"wall_mm = 1 / 0")
        try await type(bad,in:window)
        try require(store.selected?.size.wall == 0.001 && editor.string == bad,"Invalid code did not stay isolated")
        try await capture(window,"Diagnostics")
        let fixed = first.replacingOccurrences(of:"wall_mm = 1",with:"wall_mm = part.height_mm / 16")
        try await type(fixed,in:window)
        try await pause(820)
        try require(store.selected?.size.wall == 0.0015 && editor.string == fixed,"Code to model")
        try await capture(window,"Regenerated")
        try await activate("Undo",in:window)
        try require(editor.string == first && store.selected?.size.wall == 0.001,"Undo code transaction")
        try await activate("Redo",in:window)
        try require(editor.string == fixed && store.selected?.size.wall == 0.0015,"Redo code transaction")
        let corrected = store.project
        let editCount = store.history.past.count
        try await activate("Design",in:window)
        try await editNumber("Wall in millimetres","2",in:window)
        try require(store.selected?.size.wall == 0.002 && store.history.past.count == editCount + 1,"Visual edit must create just one transaction")
        try await activate("Code",in:window)
        try require(store.workspace == .code && sourceView(host)?.string.contains("wall_mm = 2") == true,"Visual edit generates source")
        try await pause(350)
        try await activate("Undo",in:window)
        try require(store.project == corrected && sourceView(host)?.string == fixed,"Visual undo failed. History \(store.history.past.map(\.title)), message \(store.message ?? "none")")
        print("PASS · one visual dimension edit, generated literals and undo to original expression")
        try await activate("Git & revisions",in:window)
        try await pause(350)
        guard let panel = window.attachedSheet else { throw StudioError("Revision sheet missing") }
        try await activate("Previous edit",in:panel)
        try await pause(780)
        try await capture(panel,"Revision")
        try await activate("Close",in:panel)
        try await pause(400)
        try await activate("Simulation",in:window)
        try await capture(window,"Solved")
        try await shortcut(window,"r",code:15)
        let after = try Verification(store.project,store.scene)
        try require(store.workspace == .verify && after.status == "PASS" && before.revision != after.revision,"All checks pass")
        try await capture(window,"Pass")
        if let beam = store.beam { store.saveVariant(beam.input) }
        try await activate("Optimize",in:window)
        try await waitForSearch(store)
        try await capture(window,"Search")
        try await activate("Compare",in:window)
        try await capture(window,"Variants")
        try await activate("Experiment",in:window)
        try await activate("Simulate four trials",in:window)
        try await capture(window,"Evidence")
        try await activate("Export",in:window)
        _ = try await waitForPDF(in:window,contains:"Beam fixture")
        try await capture(window,"Manufacture")
        try store.save(to:folder.appendingPathComponent("corrected.spanvyr"))
        try require(store.error == nil && !store.isDirty,"Save corrected fixture")
        try await activate("Design",in:window)
        store.theme = .dark
        try await capture(window,"Night")
        try store.replace(fixture)
        store.theme = .light
        try await pause(270)
        let proposal = Proposal(revision:try fixture.revision,part:fixture.parts[0].id,field:"wall_mm",value:1.5)
        let proposalText = String(decoding:try jsonBytes(proposal),as:UTF8.self)
        for approve in [false,true] {
            try await activate("Code",in:window)
            try await activate("Review proposal",in:window)
            try await pause(420)
            guard let sheet = window.attachedSheet else { throw StudioError("Review sheet") }
            func editorIn(_ node:NSView) -> NSTextView? {
                if let view = node as? NSTextView, view.isEditable { return view }
                for v in node.subviews { if let text = editorIn(v) { return text } }
                return nil
            }
            guard let host = sheet.contentView, let input = editorIn(host), sheet.makeFirstResponder(input) else { throw StudioError("Review input") }
            try await type(proposalText,in:sheet)
            try await activate("Inspect change",in:sheet)
            try await pause(500)
            try require(store.project == fixture,"Preview wrote changes")
            if approve { try await capture(sheet,"Proposal") }
            try await activate(approve ? "Approve & rebuild" : "Reject",in:sheet)
            try await pause(420)
            try require(store.selected?.size.wall == (approve ? 0.0015 : 0.001),"Proposal decision")
        }
        print("PASS · native approval and rejection")
        try store.replace(Example.bracket.project())
        store.openSketch(store.selection)
        try await pause(520)
        guard let profile = window.attachedSheet else { throw StudioError("Missing sketch") }
        try await activate("Point",in:profile)
        try await activate("Add origin point",in:profile)
        try await editNumber("Point X in millimetres","15",in:profile)
        try await capture(profile,"Points")
        try await activate("Update profile",in:profile)
        try await pause(390)
        try require(store.selected?.sketch?.points.first == V2(0.015,0) && store.project.version == 2,"Saved profile point")
        store.undo()
        try require(store.selected?.sketch?.points.isEmpty == true,"Undo point edit")
        print("PASS · sketch construction point persisted and undone")
        print("PASS · native entry, IDE failure, code diagnostics, undo/redo, visual sync, simulation, checks, compare and export")
    }
}
#endif
