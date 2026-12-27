#if STUDIO_CHECKS
import AppKit

extension EntryCheck {
    /// Sample only our native test window. No screen, microphone or other apps.
    static func demo(_ store:StudioStore,_ window:NSWindow) async throws {
        let gantry = suite == "demo"
        try store.replace(gantry ? Example.gantry.project() : Example.fixture.project())
        store.theme = .light
        try await pause(500)
        guard let host = window.contentView else { throw StudioError("No demo window") }
        let folder = self.folder
        let recorder = Task { @MainActor in
            var times:[Double] = []
            let start = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled {
                let t = ProcessInfo.processInfo.systemUptime
                let url = folder.appendingPathComponent(String(format:"demo-%04d.jpg",times.count))
                try autoreleasepool {
                    host.layoutSubtreeIfNeeded()
                    guard let rep = host.bitmapImageRepForCachingDisplay(in:host.bounds) else { throw StudioError("Capture failed") }
                    host.cacheDisplay(in:host.bounds,to:rep)
                    guard let bytes = rep.representation(using:.jpeg,properties:[.compressionFactor:0.91]) else { throw StudioError("Image encoding failed") }
                    try bytes.write(to:url)
                }
                times.append(t-start)
                let gap = max(0.005,0.10-(ProcessInfo.processInfo.systemUptime-t))
                try? await Task.sleep(for:.seconds(gap))
            }
            try jsonBytes(times).write(to:folder.appendingPathComponent("demo-times.json"))
            return times.count
        }
        defer { recorder.cancel() }
        try await pause(1050)
        let original = store.camera
        for frame in 1...26 {
            store.camera.angles.x = original.angles.x + 0.33*sin(Double(frame)*Double.pi/26)
            try await pause(86)
        }
        if gantry { try await gantryDemo(store,window) }
        else { try await fixtureDemo(store,window,host) }
        recorder.cancel()
        let count = try await recorder.value
        try require(count>80 && store.error == nil,"Incomplete recording")
        print("PASS · native entry, silent demo · \(count) frames")
    }

    private static func gantryDemo(_ store:StudioStore,_ window:NSWindow) async throws {
        try await activate("Parameters",in:window)
        try await pause(1300)
        try await activate("Interference",in:window)
        let report = try await waitForInspection(store)
        try require(report.overlaps == 2,"Two initial overlaps")
        try await pause(1450)
        try await activate("Isolate pair",in:window)
        try await pause(1250)
        try await activate("Parameters",in:window)
        try await pause(550)
        try await activate("Compare configurations",in:window)
        try await waitForStudy(store)
        try await pause(1350)
        try await activate("Inspect sample Long span",in:window)
        try await pause(1120)
        try await activate("Inspect sample Workshop",in:window)
        try await pause(980)
        try await activate("Code",in:window)
        guard let host = window.contentView, let editor = sourceView(host), editor.shared, window.makeFirstResponder(editor) else {
            throw StudioError("Missing shared assignment editor")
        }
        let token = (editor.string as NSString).range(of:"-1")
        try require(token.location != NSNotFound,"Missing guide input")
        editor.setSelectedRange(token)
        try await pause(1050)
        editor.insertText("1.5  # guide clearance in mm",replacementRange:token)
        try await pause(1870)
        try await shortcut(window,"r",code:15)
        let revised = try Verification(store.project,store.scene)
        try require(revised.status == "PASS" && store.book.matches(store.book.presets[1]),"Workshop passes")
        try await pause(1650)
        try await activate("Simulation",in:window)
        try await pause(1220)
        try await activate("Load cases",in:window)
        try await activate("Inspect peak Travel",in:window)
        try await pause(1310)
        for frame in 0...32 {
            store.probe = 0.5+0.4*sin(Double(frame)*Double.pi/16)
            try await pause(80)
        }
        try await pause(740)
        try await activate("Run checks",in:window)
        try await activate("Design study",in:window)
        store.lab.choose(store.book.variables.first { $0.name == "span" })
        store.lab.plan.samples = 5
        try await pause(310)
        try await editNumber("From","300",in:window)
        try await editNumber("Through","340",in:window)
        try await activate("Run study",in:window)
        try await waitForStudy(store)
        try require(store.lab.result?.passing == 3 && store.lab.active?.input.value == 300,"Ranked span samples")
        try await pause(1950)
        try await activate("Apply sample",in:window)
        try require(store.selected?.size.length == 0.30,"Applied 300 mm sample")
        try await pause(1060)
        try await activate("Undo",in:window)
        let restored = try store.project.revision
        try require(restored == revised.revision,"Preview the exact code revision")
        store.documentTab = .report
        try await activate("Export",in:window)
        let preview = try await waitForPDF(in:window,contains:"Adjustable gantry")
        try await pause(1540)
        try require((preview.document?.pageCount ?? 0) >= 5,"Engineering report and study pages")
        try await activate("Next page",in:window)
        try await pause(1880)
    }

    private static func fixtureDemo(_ store:StudioStore,_ window:NSWindow,_ host:NSView) async throws {
        try await activate("Verify",in:window)
        try await activate("Run checks",in:window)
        try await pause(2400)
        try await activate("Optimize",in:window)
        try await waitForSearch(store)
        try await activate("Save variant",in:window)
        try await pause(1600)
        try await activate("Code",in:window)
        try await pause(1450)
        guard let editor = sourceView(host), window.makeFirstResponder(editor) else { throw StudioError("Missing Python editor") }
        let range = (editor.string as NSString).range(of:"wall_mm = 1")
        try require(range.location != NSNotFound,"Missing dimension")
        let token = NSRange(location:NSMaxRange(range)-1,length:1)
        editor.setSelectedRange(token)
        try await pause(730)
        editor.insertText("1.5",replacementRange:token)
        try await pause(2400)
        try require(store.beam?.input.size.wall == 0.0015,"No live edit")
        try await activate("Simulation",in:window)
        try await pause(1100)
        for index in 0...23 {
            store.probe = Double(index)/23
            try await pause(77)
        }
        try await pause(850)
        try await activate("Verify",in:window)
        try await activate("Run checks",in:window)
        let report = try Verification(store.project,store.scene)
        try require(report.status == "PASS","Expected pass")
        try await pause(2300)
        try await activate("Optimize",in:window)
        try await waitForSearch(store)
        try await activate("Save variant",in:window)
        try await activate("Compare",in:window)
        try await pause(3000)
        try await activate("Export",in:window)
        _ = try await waitForPDF(in:window,contains:"Beam fixture")
        try await pause(2300)
    }
}
#endif
