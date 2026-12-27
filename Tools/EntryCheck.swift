#if STUDIO_CHECKS
import SwiftUI
import AppKit

@MainActor enum EntryCheck {
    static var folder: URL { URL(fileURLWithPath: ProcessInfo.processInfo.environment["STUDIO_OUTPUT"] ?? NSTemporaryDirectory()) }
    static var suite: String { ProcessInfo.processInfo.environment["STUDIO_SUITE"] ?? "" }
    static func pause(_ ms: Int = 210) async throws { try await Task.sleep(for: .milliseconds(ms)) }
    static func surface(_ root: NSView) -> SurfaceView? {
        if let found = root as? SurfaceView { return found }
        for v in root.subviews { if let found = surface(v) { return found } }
        return nil
    }
    static func capture(_ window: NSWindow, _ name: String) async throws {
        try await pause(340)
        guard let view = window.contentView else { throw StudioError("No content") }
        view.layoutSubtreeIfNeeded()
        let area = view.bounds
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: area) else { throw StudioError("Bitmap creation failed.") }
        view.cacheDisplay(in: area,to:bitmap)
        guard let data = bitmap.representation(using:.png,properties:[:]), data.count > 30000 else { throw StudioError("Empty render.") }
        try data.write(to: folder.appendingPathComponent(name+".png"))
        print("Capture \(name) · \(Int(area.width)) × \(Int(area.height)) pt · \(data.count) bytes")
    }

    static func pointer(_ view: NSView, from: V2, to: V2? = nil, modifiers: NSEvent.ModifierFlags = []) async throws {
        guard let window = view.window else { throw StudioError("Missing test window") }
        func event(_ kind: NSEvent.EventType, _ point: V2) throws -> NSEvent {
            let local = CGPoint(x:point.x,y:view.isFlipped ? point.y : view.bounds.height - point.y)
            let location = view.convert(local,to:nil)
            guard let event = NSEvent.mouseEvent(with:kind,location:location,modifierFlags:modifiers,
                timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,context:nil,
                eventNumber:1,clickCount:1,pressure:1), event.window === window else { throw StudioError("Local mouse event failed.") }
            return event
        }
        let down = try event(.leftMouseDown,from)
        try require(window.contentView?.hitTest(down.locationInWindow) === view, "Overlay intercepted a viewport click")
        window.sendEvent(down)
        try await pause(45)
        if let to {
            window.sendEvent(try event(.leftMouseDragged,(from + to)/2))
            try await pause(70)
            window.sendEvent(try event(.leftMouseDragged,to))
            try await pause(70)
        }
        window.sendEvent(try event(.leftMouseUp,to ?? from))
        try await pause(180)
    }
    static func key(_ win: NSWindow, _ code: UInt16, _ text: String, _ mods: NSEvent.ModifierFlags = []) async throws {
        for kind in [NSEvent.EventType.keyDown,.keyUp] {
            guard let e = NSEvent.keyEvent(with:kind, location:.zero, modifierFlags:mods, timestamp:ProcessInfo.processInfo.systemUptime,
                    windowNumber:win.windowNumber, context:nil,characters:text, charactersIgnoringModifiers:text, isARepeat:false,
                    keyCode:code), e.window === win else { throw StudioError("Key event failed.") }
            win.sendEvent(e)
        }
        try await pause(135)
    }

    static func waitForSearch(_ store:StudioStore) async throws {
        for _ in 0..<180 {
            if store.currentSweep != nil { return }
            if let e = store.searchError { throw StudioError(e) }
            try await pause(50)
        }
        throw StudioError("No search result within 9 s")
    }

    static func selectedInput(_ store:StudioStore) throws -> BeamInput {
        guard let beam = store.candidate?.beam.input else { throw StudioError("Candidate") }
        return beam
    }

    /// Compare what the native sheet actually displays with the error of a
    /// cubic interpolant of a quartic displacement, in millimetres and N.
    static func checkUniformDemo(_ panel:NSWindow,_ store:StudioStore) async throws {
        let original = store.project
        try await activate("Demo · 180 N/m",in:panel,editor:true)
        try await capture(panel,"Convergence")
        let nodes = try controls(panel,save:"Convergence")
        let cells:[(Double,CGRect)] = nodes.compactMap { row in
            guard row.role == "AXStaticText", let n = Double(row.value), let rect = row.screenFrame else { return nil }
            return (n,rect)
        }
        // Two rectangular flanges and a 4 × 16 web, using parallel axes.
        let flange = 38.0 * 64.0 / 12.0 + 152.0 * 100.0
        let web = 4.0 * 4096.0 / 12.0
        let inertia = 2 * flange + web
        var printed = [String]()
        for count in [2,4,8,16,32] {
            guard let label = cells.first(where:{ $0.0 == Double(count) }) else {
                throw StudioError("Missing visible FE mesh size \(count)")
            }
            let row = cells.filter { $0.1.midX > label.1.midX && abs($0.1.midY-label.1.midY)<5 }
                .sorted { $0.1.midX < $1.1.midX }
            try require(row.count == 2,"Expected two numeric error cells at \(count) elements")
            let h = 240.0/Double(count)
            let mm = 0.18*h*h*h*h/(384*3000*inertia)
            let mpa = 0.18*h*h*12/(12*inertia)
            // Allow the displayed precision and accumulated roundoff of the fine mesh.
            try require(abs(row[0].0/mm-1)<0.002 && abs(row[1].0/mpa-1)<0.0001,
                        "Displayed FE error disagrees at \(count) elements, \(row[0].0) mm and \(row[1].0) MPa")
            printed.append("\(count) · \(row[0].0) mm · \(row[1].0) MPa")
        }
        try await activate("Current study",in:panel,editor:true)
        try await pause(240)
        let restored = try controls(panel).filter { $0.role == "AXStaticText" }.compactMap { Double($0.value) }
        try require(restored.filter({ abs($0) < 1e-8 }).count >= 10 && store.project == original,
                    "Switching back should restore all five point-load rows without changing the project")
        print("PASS · 180 N/m demo, displayed FE errors · "+printed.joined(separator:" / "))
        print("PASS · toggled the FE demo and restored the point-load comparison without editing the project")
    }

    static func run(_ store: StudioStore) async {
        do {
            try await pause(750)
            guard let window = NSApp.windows.first(where: { $0.contentView.flatMap(surface) != nil }),
                  let host = window.contentView, let view = surface(host) else { throw StudioError("No native surface") }
            store.theme = suite == "capture" ? .light : .dark
            window.setContentSize(NSSize(width: 1440,height: 900))
            if suite == "demo" || suite == "fixture-demo" { try await demo(store,window); exit(0) }
            if suite == "workbench" { try await workbench(store,window); exit(0) }
            if suite == "ide" { try await ideFlow(store,window); exit(0) }
            if suite == "restore" {
                try recoveryTest(store)
                print("PASS · native entry, recovery")
                exit(0)
            }
            try await capture(window,"Design")
            try require(!store.isDirty && store.project.parts.count == 22 && store.selected?.kind == .beam, "Initial project")
            try require(view.renderedFrames > 0, "No Metal viewport drawn")
            print("Surface \(view.frame) · \(view.renderedFrames) frames")
            if suite == "capture" { print("PASS · native entry, launch capture"); exit(0) }
            if suite == "standalone" {
                try await selfContainedTests(store,window)
                print("PASS · native entry, no optional bridge")
                exit(0)
            }
            if suite == "layouts" {
                try await layoutTests(store,window)
                print("PASS · native entry, layouts")
                exit(0)
            }
            if suite == "modeling" {
                try await modelingTests(store,window)
                print("PASS · native entry, modeling")
                exit(0)
            }
            if suite == "access" {
                try await accessTests(store,window)
                print("PASS · native entry, accessibility")
                exit(0)
            }
            if suite == "documents" {
                try await documentTests(store,window)
                print("PASS · native entry, documentation")
                exit(0)
            }

            let initial = store.project
            let size = view.bounds.size.vector
            let lens = store.camera.lens(size)
            let centre = lens.project(V3(0,0.1,0))
            let weight = lens.project(V3(0.125,0.034,0))
            try require(store.displayed.picking(lens.ray(at:weight)).flatMap { store.project.part($0.id)?.name } == "Test weight", "Weight ray")
            try await pointer(view, from: weight)
            try require(store.selected?.name == "Test weight", "Weight picking, found \(store.selected?.name ?? "none")")
            try await pointer(view, from: centre)
            try require(store.selected?.kind == .beam, "Beam picking")
            let start = store.camera
            try await pointer(view,from:centre,to:centre + V2(34,-12))
            try require(store.camera.angles != start.angles, "Drag to orbit")
            try await pointer(view,from:centre,to:centre + V2(16,17),modifiers:.shift)
            try require(store.camera.target != start.target,"Shift drag to pan")
            try await key(window, 35, "p")
            try require(store.camera.perspective,"Projection key")
            try await key(window,24,"=")
            try require(store.camera.zoom > 1,"Zoom key")
            try await key(window,18,"1")
            try require(!store.camera.perspective && store.camera.angles == .zero,"Front view key")
            try await key(window,124,"\u{f703}")
            try require(store.camera.angles.x != 0,"Arrow key orbit")
            print("PASS · picked two components, orbited, panned, switched projection, zoomed and navigated by keyboard")
            store.camera = start
            store.pointer = .move
            try await pause()
            try await pointer(view, from:centre, to:centre+V2(30,8))
            try require(store.history.past.count == 1 && store.project != initial, "Coalesced drag")
            store.undo()
            try require(store.project == initial, "Undo gesture")
            store.redo()
            try require(store.project != initial, "Redo gesture")
            store.undo()
            store.pointer = .measure
            try await pause()
            try await pointer(view, from:centre)
            try await pointer(view, from:weight)
            try require((store.distance ?? 0) > 0.09, "Measure two parts")
            store.pointer = .select
            store.editPart("Change height") { $0.size.height = 0.03 }
            let changed = store.project
            let file = folder.appendingPathComponent("Edited.spanvyr")
            try store.save(to:file)
            try store.replace(Example.coupon.project())
            try store.open(file)
            try require(store.project == changed && !store.isDirty,"Reopen")
            print("PASS · move, undo, redo, measure, edit and reopen")
            try store.replace(initial)
            try store.replace(Example.bracket.project())
            store.openSketch(store.selection)
            try await pause(460)
            guard let sheet = window.attachedSheet else { throw StudioError("No sketch sheet.") }
            try await capture(sheet,"Sketch")
            store.sheet = nil
            try await pause(380)
            try require(store.commitSketch(SketchDraft.bracket().sketch,depth:0.024), "Sketch commit")
            try require(abs((store.body?.geometry.properties.volume ?? 0) * 1e9 - 44160) < 1e-4,"Sketch extrusion volume")
            store.undo()
            try require(store.project == Example.bracket.project(), "Undo profile")
            print("PASS · open constrained sketch, change depth, undo")
            if SolidKernel.available {
                try store.present(Example.flange.project(), url:nil)
                for _ in 0..<540 {
                    if store.busy == nil { break }
                    try await pause(50)
                }
                try require(store.busy == nil && store.error == nil && store.selected?.stack.count == 6, "Optional OCCT · " + (store.error ?? "Missing bearing plate"))
                try await capture(window,"Bearing")
                let bytes = try SolidKernel.step(store.project,scene:store.scene)
                try require(bytes.count > 1000, "STEP output")
                print("PASS · in-app solid kernel and verified STEP under IP denial")
            }
            try store.replace(initial)
            store.workspace = .assembly
            store.assemblyTab = .inspect
            store.setExplode(0.72)
            store.display.cut = CutPlane(axis:.z,fraction:0.50)
            try await capture(window,"Assembly")
            try require((store.slice?.area ?? 0) > 0 && store.project == initial, "Exploded section is view-only")
            store.workspace = .design
            store.fit()
            store.workspace = .simulation
            try await capture(window,"Simulation")
            let test = store.project
            store.preset(.front)
            try await pause(160)
            guard let beamView = window.contentView.flatMap(surface), let active = store.beam else {
                throw StudioError("No beam for the rotation test")
            }
            let location = 0.21
            let slope = 10*location*(0.48-location)/(2*active.ei)
            let delta = 10*location*location*(0.72-location)/(6*active.ei)
            let angle = atan(slope*store.gain)
            let front = V3(0.09+0.01*sin(angle),0.01*cos(angle)-store.gain*delta,0.019)
            let target = store.camera.lens(beamView.bounds.size.vector).project(front)
            try await pointer(beamView,from:target)
            try require(abs(store.probe-0.875)<0.0005, "Pointer missed the original station of the deflected flange")
            print("PASS · clicked deformed flange at x = 210 mm · material station \(number(240*store.probe)) mm")
            store.probe = 0.5
            store.fitStudy()
            let beforeFrames = view.renderedFrames
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                store.playing = true
                try await pause(700)
                store.playing = false
                store.animateFrame(1)
                try require(view.renderedFrames > beforeFrames + 2 && store.project == test, "Display-only animation")
                print("PASS · animated \(view.renderedFrames-beforeFrames) frames in check build")
            }
            store.sheet = .elements
            try await pause(450)
            guard let elements = window.attachedSheet else { throw StudioError("Missing beam FE view") }
            try await capture(elements,"Elements")
            try await checkUniformDemo(elements,store)
            store.sheet = nil
            try await pause(300)
            guard let beam = store.selection else { throw StudioError("No beam.") }
            store.setLoad("Pin + roller",id:beam) { $0 = BeamCase(support:.simple,force:45,fraction:0.64,distributed:85,couple:0.72) }
            store.field = .shear
            store.fitStudy()
            try await capture(window,"Shear")
            for (preset,label) in [(ViewAngle.top,"Top"),(.back,"Back"),(.bottom,"Bottom")] {
                store.preset(preset)
                try await capture(window,"Loads-"+label)
            }
            try require(store.studyScene?.bodies.first?.jump != nil && store.beam?.load.force == 45,"View changes preserve shear discontinuity")
            store.undo()
            try store.replace(Example.bridge.project())
            store.workspace = .simulation
            store.field = .force
            store.jointIndex = 3
            try await capture(window,"Bridge")
            try require(store.study.problem == nil,"Truss analysis")
            print("PASS · native simulation and diagrams")
            try store.replace(initial)
            store.workspace = .optimize
            try await waitForSearch(store)
            try await capture(window,"Optimize")
            guard let best = store.candidate, let active = store.beam else { throw StudioError("Empty search") }
            try require(best.feasible && best.id == store.currentSweep?.best?.id,"Default recommendation")
            store.saveVariant(active.input)
            store.saveVariant(best.beam.input)
            store.frontierStep(1)
            try require(store.candidate?.id != best.id,"Pareto navigation")
            store.applyVariant(try selectedInput(store))
            store.exploration = .compare
            try await capture(window,"Compare")
            store.exploration = .sensitivity
            try await capture(window,"Sensitivity")
            store.exploration = .challenge
            store.challenge = .arm
            store.applyVariant(store.challenge.input)
            try await waitForSearch(store)
            guard let challenge = store.currentSweep, let winner = challenge.best else { throw StudioError("Challenge") }
            try require(challenge.feasibleCount == 79,"Independent loaded arm count")
            store.applyVariant(winner.beam.input)
            store.saveVariant(winner.beam.input,challenge:.arm)
            try await capture(window,"Challenge")
            try require(store.project.variants.last?.challenge == .arm && store.error == nil,"Record challenge")
            print("PASS · optimization, comparison, sensitivity and challenge")
            try store.replace(initial)
            store.workspace = .experiment
            try await capture(window,"Notebook")
            store.readingDraft = ReadingDraft(name:"QA fixture",position:"100",raw:"0.33",zero:"0.02",gain:"2",bound:"0.02")
            let manual = try store.readingPreview()
            store.record(manual,expected:store.selection)
            try require(store.currentReading == manual && store.readingDraft.raw.isEmpty,"Test-only manual entry")
            store.undo()
            try require(store.project.readings.isEmpty,"Undo manual test reading")
            store.simulateReadings()
            try await capture(window,"Experiment")
            try require(store.notebook.count == 4 && store.notebook.allSatisfy { $0.source == .simulated },"Simulated only")
            let trial = try store.currentReading?.result()
            try require(abs((trial?.difference.residual ?? 0)-0.000025) < 1e-12,"Signed residual under sandbox")
            let notebookFile = folder.appendingPathComponent("Trials.spanvyr")
            let originalTrials = store.project
            try store.save(to:notebookFile)
            try store.replace(Example.coupon.project())
            try store.open(notebookFile)
            try require(store.project == originalTrials && store.notebookSource == .simulated && store.notebook.count == 4,
                        "Trial persistence")
            print("PASS · test-only manual input removed, four simulated readings, uncertainty plot, save and reopen")
            try await documentTests(store,window)
            try store.replace(initial)
            store.theme = .light
            window.setContentSize(NSSize(width: 1200,height: 770))
            try await capture(window,"Light")
            store.theme = suite == "capture" ? .light : .dark
            window.setContentSize(NSSize(width: 960,height: 650))
            try await capture(window,"Compact")
            store.textScale = 1.25
            try await capture(window,"LargeText")
            print("PASS · native entry through StudioApp")
            exit(0)
        } catch {
            print("FAIL · \(error.localizedDescription)")
            exit(1)
        }
    }
}
#endif
