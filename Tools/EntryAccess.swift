#if STUDIO_CHECKS
import AppKit
import SwiftUI

/// Local AppKit inspection of our own window. No system-wide AX client, event tap, global input or settings.
@MainActor struct StudioAccessNode {
    let object: NSObject
    let role, name, title, value, description, help, placeholder, detail: String
    var row:String {
        [role,title,name,value,description,help,placeholder,detail].map { $0.replacingOccurrences(of:"\n",with:" ") }.joined(separator:" | ")
    }
    var screenFrame:CGRect? {
        guard object.responds(to:NSSelectorFromString("accessibilityFrame")) else { return nil }
        return (object.value(forKey:"accessibilityFrame") as? NSValue)?.rectValue
    }
}

extension EntryCheck {
    static func controls(_ window:NSWindow, save:String? = nil, dense:Bool = false) throws -> [StudioAccessNode] {
        guard let view = window.contentView else { throw StudioError("No local UI") }
        var seen = [ObjectIdentifier:AnyObject](), rows = [StudioAccessNode]()
        func visit(_ ref:AnyObject,_ depth:Int) {
            let id = ObjectIdentifier(ref)
            guard depth<50,seen.count<2400,seen[id]==nil,let node = ref as? NSObject else { return }
            seen[id] = ref
            func read(_ s:Selector) -> AnyObject? {
                guard node.responds(to:s) else { return nil }
                return node.perform(s)?.takeUnretainedValue()
            }
            func string(_ s:Selector) -> String {
                let v = read(s)
                return (v as? String) ?? (v as? NSNumber)?.stringValue ?? ""
            }
            var caption = ""
            if let titled = read(#selector(NSAccessibilityProtocol.accessibilityTitleUIElement)) as? NSObject {
                let selector = #selector(NSAccessibilityProtocol.accessibilityValue)
                if titled.responds(to:selector) { caption = titled.perform(selector)?.takeUnretainedValue() as? String ?? "" }
            }
            let row = StudioAccessNode(object:node,
                role:string(#selector(NSAccessibilityProtocol.accessibilityRole)),
                name:string(#selector(NSAccessibilityProtocol.accessibilityLabel)),
                title:string(#selector(NSAccessibilityProtocol.accessibilityTitle)),
                value:string(#selector(NSAccessibilityProtocol.accessibilityValue)),
                description:string(#selector(NSAccessibilityProtocol.accessibilityValueDescription)),
                help:string(#selector(NSAccessibilityProtocol.accessibilityHelp)),
                placeholder:string(#selector(NSAccessibilityProtocol.accessibilityPlaceholderValue)),
                detail:caption+" "+String(describing:Swift.type(of:node)))
            if !row.role.isEmpty { rows.append(row) }
            let ordered = read(#selector(NSAccessibilityProtocol.accessibilityChildrenInNavigationOrder)) as? [AnyObject] ?? []
            let children = ordered + (read(#selector(NSAccessibilityProtocol.accessibilityChildren)) as? [AnyObject] ?? [])
            for child in children { visit(child,depth+1) }
            if let contents = read(#selector(NSAccessibilityProtocol.accessibilityContents)) as? [AnyObject] {
                for child in contents { visit(child,depth+1) }
            }
            if let document = (node as? NSScrollView)?.documentView { visit(document,depth+1) }
        }
        visit(window,0)
        visit(view,0)
        func subviews(_ node:NSView,depth:Int) {
            visit(node,depth)
            for child in node.subviews { subviews(child,depth:depth+1) }
        }
        subviews(view,depth:0)
        // SwiftUI may lazily expose off-tree descendants on an in-window accessibility hit test.
        let small = dense || view.bounds.width < 950
        for x in stride(from:12,to:Int(view.bounds.width),by:small ? 23 : 78) {
            for y in stride(from:11,to:Int(view.bounds.height),by:small ? 18 : 31) {
                let point = window.convertPoint(toScreen:CGPoint(x:x,y:y))
                if let hit = view.accessibilityHitTest(point) as? NSObject { visit(hit,0) }
            }
        }
        if let save {
            let text = rows.map(\.row).joined(separator:"\n")
            try text.write(to:folder.appendingPathComponent("Access-"+save+".txt"),atomically:true,encoding:.utf8)
            print("Accessibility · \(save) · \(rows.count) elements")
        }
        return rows
    }

    static func localClick(_ win:NSWindow, at point:CGPoint, editor:Bool = false) async throws {
        guard let content = win.contentView, point.x>=0, point.y>=0,point.x<content.bounds.width,point.y<content.bounds.height else {
            throw StudioError("Event target outside the test window")
        }
        func mouse(_ kind:NSEvent.EventType) throws -> NSEvent {
            guard let event = NSEvent.mouseEvent(with:kind,location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,
                windowNumber:win.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1), event.window === win else {
                throw StudioError("Bad local UI target")
            }
            return event
        }
        let down = try mouse(.leftMouseDown), up = try mouse(.leftMouseUp)
        if editor {
            NSApp.postEvent(up,atStart:true)
            win.sendEvent(down)
        } else {
            win.sendEvent(down)
            try await pause(50)
            win.sendEvent(up)
        }
        try await pause(200)
    }

    static func activate(_ name:String,in window:NSWindow,role:String? = nil,editor:Bool = false) async throws {
        func match(_ node:StudioAccessNode) -> Bool {
            (node.name==name || node.title==name) && (role==nil || node.role==role)
        }
        var result = try controls(window).first(where:{ match($0) })
        if result == nil { result = try controls(window,dense:true).first(where:{ match($0) }) }
        guard let target = result, let rect = target.screenFrame else { throw StudioError("Missing local control “"+name+"”") }
        let point = window.convertPoint(fromScreen:CGPoint(x:rect.midX,y:rect.midY))
        print("Activating \(name) at \(Int(point.x)),\(Int(point.y))")
        try await localClick(window,at:point,editor:editor)
    }

    static func shortcut(_ win:NSWindow,_ text:String,code:UInt16,flags:NSEvent.ModifierFlags = [.command]) async throws {
        guard let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:flags,
            timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:win.windowNumber,context:nil,characters:text,
            charactersIgnoringModifiers:text.lowercased(),isARepeat:false,keyCode:code), event.window === win else {
            throw StudioError("Key equivalent target")
        }
        let menu = NSApp.mainMenu
        for item in menu?.items ?? [] { item.submenu?.update() }
        let byWindow = win.performKeyEquivalent(with:event)
        let handled = byWindow || menu?.performKeyEquivalent(with:event)==true
        try require(handled,"Unclaimed app shortcut "+text)
        try await pause(460)
    }

    static func type(_ text:String,in window:NSWindow) async throws {
        guard let field = window.firstResponder as? NSTextView else { throw StudioError("Expected active text editor") }
        field.selectAll(nil)
        field.insertText(text,replacementRange:NSRange(location:NSNotFound,length:0))
        try await pause(130)
    }

    static func slider(_ label:String,in parent:NSView?) -> IncrementSlider? {
        if let item = parent as? IncrementSlider,item.accessibilityLabel() == label { return item }
        for child in parent?.subviews ?? [] {
            if let item = slider(label,in:child) { return item }
        }
        return nil
    }

    static func exerciseSliders(_ store:StudioStore,_ window:NSWindow) async throws {
        guard let probe = slider("Probe position",in:window.contentView), window.makeFirstResponder(probe) else { throw StudioError("Probe focus") }
        try await key(window,124,"\u{f703}")
        try require(abs(store.probe-0.51)<1e-12,"Probe right arrow")
        try await key(window,123,"\u{f702}",.shift)
        try require(abs(store.probe-0.41)<1e-12,"Probe shift left")
        try require(probe.accessibilityPerformIncrement(),"Accessibility slider increment")
        try await pause(100)
        try require(abs(store.probe - 0.42)<1e-12,"Probe accessibility action changed value")
        try require(probe.cell?.accessibilityValueDescription()?.contains("100.8 mm")==true,"Probe announces current station")
        guard let load = slider("Force location",in:window.contentView),window.makeFirstResponder(load) else { throw StudioError("Force focus") }
        try await key(window,124,"\u{f703}")
        try require(store.history.past.isEmpty, "At upper bound slider cannot add history")
        try await key(window,123,"\u{f702}")
        try require(store.beam?.load.fraction == 0.99 && store.history.past.count == 1 && !store.history.isGrouping,"Force slider commits key edit")
        store.undo()
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            store.playing = true
            try await pause(350)
            try require(store.phase < 1,"Animation has moved")
        }
        store.reduceMotion = true
        try await pause(300)
        try require(!store.playing && store.phase == 1,"Reduce Motion clears animation")
        guard let phase = slider("Fraction of displayed motion",in:window.contentView), window.makeFirstResponder(phase) else { throw StudioError("Motion focus") }
        try await key(window,123,"\u{f702}",.shift)
        try require(!store.playing && abs(store.phase-0.9)<1e-12,"Manual motion under Reduce Motion")
        let frozen = store.phase
        try await pause(260)
        try require(store.phase==frozen,"Reduced motion unexpectedly animated")
        store.reduceMotion = false
        store.animateFrame(1)
        print("PASS · graph semantics, slider keyboard edits and accessible action, Reduce Motion, manual shape scale")
    }

    static func accessTests(_ store:StudioStore,_ window:NSWindow) async throws {
        _ = NSApp.accessibilityChildren()
        let initial = Example.rig.project()
        try store.replace(initial)
        store.theme = .dark
        try await pause(300)
        _ = window.contentView?.accessibilityChildren()
        _ = window.accessibilityChildren()
        _ = try controls(window)
        try await pause(780)
        let design = try controls(window,save:"Design")
        let workspaces = Workspace.modes.map(\.rawValue)
        try require(design.filter { $0.role == "AXButton" && workspaces.contains($0.name) }.prefix(5).map(\.name) == workspaces,"Workspace traversal order")
        let viewport = design.first { $0.name == "3D viewport" && $0.role=="AXGroup" }
        try require(viewport?.value.contains("Test beam") == true && viewport?.help.contains("arrows") == true,"Viewport description")
        try require(design.contains { $0.role == "AXPopUpButton" && $0.name=="Beam section" && $0.value == "I-beam" } &&
                    design.contains { $0.role=="AXPopUpButton" && $0.name=="Material library" && $0.value=="PLA" }, "Section and material control semantics")
        try require(design.contains { $0.name == "Height in millimetres" && $0.value == "24" && $0.role == "AXTextField" },"Labelled dimension")
        try await activate("Height in millimetres",in:window,role:"AXTextField",editor:true)
        try await type("27",in:window)
        try await shortcut(window,"z",code:6)
        try require((window.firstResponder as? NSTextView)?.string=="24" && !store.history.canUndo,"First text undo with clean project")
        try await shortcut(window,"Z",code:6,flags:[.command,.shift])
        try require((window.firstResponder as? NSTextView)?.string=="27" && !store.history.canUndo,"First text redo")
        try await key(window,53,"\u{1b}")
        try require(store.project == initial && !store.history.canUndo,"Escape cancels dimension")
        try await activate("Height in millimetres",in:window,role:"AXTextField",editor:true)
        try await type("26",in:window)
        try await key(window,36,"\r")
        try require(abs((store.selected?.size.height ?? 0)-0.026)<1e-10 && store.history.past.count==1,"Return commits a single edit")
        let updatedHeight = try controls(window).first { $0.role=="AXTextField" && $0.name=="Height in millimetres" }
        try require(updatedHeight?.value=="26","Return must refresh the visible and accessible height immediately")
        try await activate("Width in millimetres",in:window,role:"AXTextField",editor:true)
        try await type("47",in:window)
        try await shortcut(window,"z",code:6)
        try require((window.firstResponder as? NSTextView)?.string=="38" && store.history.past.count==1,"Undo within active width editor must preserve the prior model edit")
        try await shortcut(window,"Z",code:6,flags:[.command,.shift])
        try require((window.firstResponder as? NSTextView)?.string=="47" && store.history.past.count==1,"Redo within active editor")
        try await key(window,53,"\u{1b}")
        try await activate("Width in millimetres",in:window,role:"AXTextField",editor:true)
        try await key(window,48,"\t")
        try require((window.firstResponder as? NSTextView)?.string=="26","Tab from width to height")
        try await type("invalid",in:window)
        try await key(window,36,"\r")
        try require(store.history.past.count==1,"Invalid number cannot change the project")
        guard let view = window.contentView.flatMap(surface), window.makeFirstResponder(view) else { throw StudioError("Viewport focus") }
        try await pause(150)
        try await shortcut(window,"z",code:6)
        try require(store.project==initial,"Undo from window key equivalent")
        try await shortcut(window,"Z",code:6,flags:[.command,.shift])
        try require(store.history.past.count==1,"Redo from window key equivalent")
        try await shortcut(window,"z",code:6)
        try require(store.project == initial,"Undo after redo")
        print("PASS · workspace order, viewport semantics, Escape, Return, Tab, invalid edit, text and project undo/redo")
        try await shortcut(window,"k",code:40)
        guard let palette = window.attachedSheet else { throw StudioError("Missing command palette") }
        try await type("simulation workspace",in:palette)
        try await key(palette,36,"\r")
        try await pause(450)
        try require(window.attachedSheet==nil && store.studying,"Keyboard command palette")
        try await shortcut(window,"1",code:18)
        try require(store.workspace == .design,"Command 1")
        print("PASS · keyboard command palette and workspace shortcut")
        try await shortcut(window,"v",code:9,flags:[.command,.option])
        guard let surfaceView = window.firstResponder as? SurfaceView else { throw StudioError("Focus viewport shortcut") }
        try require((surfaceView.accessibilityCustomActions()?.count ?? 0)>=4,"Accessible viewport actions")
        let originalCamera = store.camera
        try await key(window,124,"\u{f703}")
        let updatedCamera = try controls(window).first(where:{ $0.name=="3D viewport" })
        try require(store.camera != originalCamera && updatedCamera?.value.contains("zoom") == true && updatedCamera?.value != viewport?.value,"Camera announces changes")
        store.camera = originalCamera
        try await shortcut(window,"L",code:37,flags:[.command,.shift])
        guard let landmark = window.attachedSheet else { throw StudioError("Reference measurement shortcut") }
        try await key(landmark,36,"\r")
        try await pause(290)
        try require(store.measures.count==1 && store.measures.first==store.body?.frame.origin,"Keyboard landmark")
        store.pointer = .select
        print("PASS · focus viewport without clicking, camera value, keyboard datum measurement")
        try await activate("Learn",in:window)
        try await pause(300)
        guard let lesson = window.attachedSheet else { throw StudioError("No lesson sheet") }
        _ = try controls(lesson,save:"Lesson")
        try await capture(lesson,"Prediction")
        try await pause(320)
        try await activate("One eighth",in:lesson)
        try await capture(lesson,"Lesson")
        let answered = try controls(lesson,save:"Answered")
        try require(answered.contains { $0.role=="AXImage" && $0.value.contains("24 mm") && $0.value.contains("0.222 mm") },"Lesson curve announces both values")
        try await activate("Results & equations",in:lesson)
        try await pause(250)
        try await activate("Decrease Depth in millimetres",in:lesson)
        try await capture(lesson,"Equations")
        let adjusted = try controls(lesson,save:"Adjusted")
        try require(adjusted.contains { $0.name=="Increase Depth in millimetres" && $0.value=="23 mm" },"Depth changed through button")
        try await activate("Enter a reading",in:lesson)
        try await pause(650)
        try require(store.workspace == .experiment && store.project.variants.count==2 && store.notebook.isEmpty, "Lesson continued in Experiment")
        try require(abs((store.beam?.tip ?? 0)-0.0002524862332538834)<1e-12 && abs((store.beam?.mass ?? 0)-0.205344)<1e-10, "Adjusted 23 mm lesson mass and deflection")
        print("PASS · predicted, adjusted, opened 23 mm lesson in Experiment with computed 0.252486 mm and 205.344 g")
        try store.replace(initial)
        try await pause(440)
        for mode in [Workspace.simulation,.assembly,.optimize,.experiment,.documentation] {
            store.workspace = mode
            try await pause(500)
            let tree = try controls(window,save:mode.rawValue)
            if mode == .simulation {
                let names = Set(tree.filter { $0.role=="AXSlider" && $0.description.contains("percent") }.map(\.name))
                try require(names == Set(["Probe position","Force location","Fraction of displayed motion"]),"Unit-bearing native sliders")
                try require(tree.contains { $0.role=="AXImage" && $0.name.contains("along beam") && $0.value.contains("mm") },"Spoken diagram and value")
                try await activate("Point force in newtons",in:window,role:"AXTextField",editor:true)
                try await type("-0.00000000000001",in:window)
                try await key(window,36,"\r")
                try await pause(210)
                let smallForce = try controls(window,save:"TinyLoad").first { $0.name=="Point force in newtons" && $0.role=="AXTextField" }
                try await capture(window,"TinyLoad")
                try require(store.beam?.load.force == -1e-14 && smallForce?.value=="-0.00000000000001" && (store.beam?.tip ?? 0)<0,"Tiny signed load in model and field")
                print("PASS · signed load reflected by the model and field after Return")
                store.undo()
                try await pause(180)
                try await exerciseSliders(store,window)
                try require(store.project == initial,"Transient controls or undo changed project")
            }
            if mode == .optimize {
                try require(tree.contains { $0.role=="AXImage" && $0.name=="Mass versus deflection" && $0.value.contains("Pareto") },"Pareto chart summary")
                try await activate("Plot point number",in:window,role:"AXTextField",editor:true)
                try await type("2",in:window)
                try await key(window,36,"\r")
                let selected = store.currentSweep?.candidates.filter(\.feasible).dropFirst().first?.id
                try require(selected != nil && store.candidate?.id == selected,"Enter plot position")
                try await activate("Next plotted design",in:window)
                try require(store.candidate?.id == store.plottedIDs[2],"Advance in plot order")
                print("PASS · chart navigation by number and by next point")
            }
            if mode == .documentation {
                try require(tree.contains { $0.role=="AXImage" && $0.name.hasPrefix("Technical drawing") && $0.value.contains("Flexure rig") },"Drawing announces text")
                try require(tree.contains { $0.role=="AXTextArea" && $0.name=="Project annotation" },"Named annotation field")
                try await activate("Project annotation",in:window,role:"AXTextArea",editor:true)
                try await type("Revision from the local field",in:window)
                try await key(window,53,"\u{1b}")
                try require(store.project.note=="Revision from the local field" && !store.history.isGrouping,"Note editor and grouped commit")
                _ = try await waitForPDF(in:window,contains:"Revision from the local field")
                store.undo()
                try require(store.project==initial,"Remove test annotation with undo")
                try await shortcut(window,"p",code:35)
                try await pause(430)
                try await activate("Next page",in:window)
                let next = try controls(window,save:"PageTwo")
                try require(next.contains { $0.role=="AXImage" && $0.name.hasPrefix("Engineering report, page 2") },"Preview page navigation")
                try await activate("Read page text",in:window)
                let textPage = try controls(window,save:"TextPage")
                try require(textPage.contains { $0.value.contains("Flexure rig") || $0.value.contains("PARTS") },"Read report text")
                print("PASS · typed annotation, drawing revision, undo, report page navigation and text alternative")
            }
            if mode == .experiment {
                let required = ["Trial label, optional","Station in percent","Raw dial in millimetres","Zero in millimetres","Gain multiplier","Absolute uncertainty bound in millimetres"]
                let fields = tree.filter { $0.role=="AXTextField" && required.contains($0.name) }.map(\.name)
                try require(fields == required,"Trial controls have distinct names, units and order")
                try await activate(required[2],in:window,role:"AXTextField",editor:true)
                try await type("0.33",in:window)
                try await key(window,48,"\t")
                try await type("0.02",in:window)
                try await key(window,48,"\t")
                try await type("2",in:window)
                try await key(window,48,"\t")
                try await type("0.02",in:window)
                try await key(window,36,"\r")
                try await pause(350)
                let obs = try store.readingPreview().result()
                try require(abs(obs.difference.calibrated-0.00062)<1e-12,"Typed calibration")
                _ = try controls(window,save:"SaveTest")
                try await activate("Save manual reading",in:window)
                try require(store.project.readings.count == 1 && store.readingDraft.raw.isEmpty,"Save and clear trial")
                store.undo()
                try require(store.project == initial,"Discard disposable test reading")
                print("PASS · typed notebook entries, calibrated, saved, cleared and removed test fixture")
            }
        }
        try store.replace(initial)
    }
}
#endif
