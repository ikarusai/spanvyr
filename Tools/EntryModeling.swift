#if STUDIO_CHECKS
import AppKit

extension EntryCheck {
    static func editNumber(_ label:String,_ value:String,in win:NSWindow) async throws {
        try await activate(label,in:win,role:"AXTextField",editor:true)
        try await type(value,in:win)
        try await key(win,36,"\r")
        try await pause(140)
    }

    static func modelingTests(_ store:StudioStore,_ window:NSWindow) async throws {
        let rig = Example.rig.project()
        let id = rig.parts[0].id
        let mass = store.scene.mass
        try await activate("Anchor block, Block / cube",in:window)
        try require(store.selected?.name=="Anchor block","Component list selection")
        try await activate("Test beam, Beam",in:window)
        try await activate("Lock component",in:window)
        try require(store.selection==id && store.selected?.locked==true,"Lock from inspector")
        try await activate("Undo",in:window)
        try require(store.project==rig,"Toolbar undo")
        try await activate("Duplicate",in:window)
        try require(store.selection != id && store.project.parts.count==23 && abs(store.scene.mass-mass-0.1095168)<1e-10,"Duplicate mass and ID")
        try await activate("Delete",in:window)
        try require(store.project==rig && store.selection==id,"Delete copy safely")
        try await activate("Assembly",in:window)
        try await activate("Explode",in:window)
        try require(store.explode>0 && store.explodedScene != nil,"Exploded assembly")
        try await activate("Section",in:window)
        try require((store.slice?.area ?? 0)>0,"Cut area shown")
        try await activate("Design",in:window)
        try require(store.project==rig && store.explode==0 && store.slice==nil && store.scene.mass==mass,"Restore original assembly")
        print("PASS · actual outline selection, lock, undo, duplicate, delete, explode, section and restore")

        try store.replace(Example.bracket.project())
        try await pause(490)
        try await activate("Edit sketch",in:window)
        try await pause(300)
        guard let sketch = window.attachedSheet else { throw StudioError("Expected sketch") }
        try await activate("Clear",in:sketch)
        try await activate("Rectangle",in:sketch)
        try await activate("Insert at centre",in:sketch)
        try await capture(sketch,"Rectangle")
        try await activate("Update profile",in:sketch)
        try await pause(420)
        let rectangle = store.body?.geometry.properties.volume ?? 0
        try require(window.attachedSheet==nil && abs(rectangle*1e9-43_200)<1e-6,"Expected 60 × 40 × 18 mm extrusion")
        try await activate("Undo",in:window)
        try require(store.project==Example.bracket.project(),"Undo complete sketch")
        print("PASS · edited the L sketch to a rectangular extrusion of 43,200 mm³, then restored its constraints")

        if SolidKernel.available {
            let plate = Project(title:"Plate check",parts:[Part.make(.plate)])
            try store.replace(plate)
            try await pause(380)
            try await activate("FEATURES",in:window,role:"AXButton")
            try await activate("Add solid feature",in:window)
            try await pause(360)
            guard let feature = window.attachedSheet else { throw StudioError("Expected feature settings") }
            try await editNumber("Radius in millimetres","5",in:feature)
            try await capture(feature,"ThroughHole")
            try await activate("Apply",in:feature)
            for _ in 0..<530 {
                if store.busy==nil { break }
                try await pause(50)
            }
            try await pause(460)
            let actual = (store.body?.geometry.properties.volume ?? 0)*1e9
            try require(store.error==nil && store.selected?.stack.count==1 && abs(actual-(36000-150*Double.pi))<1e-5,"Hole volume \(actual), \(store.error ?? "no error")")
            try await activate("Undo",in:window)
            try require(store.project==plate,"Undo drilled hole")
            try await activate("Redo",in:window)
            try require(abs((store.body?.geometry.properties.volume ?? 0)*1e9-actual)<1e-6,"Redo drilled hole")
            print("PASS · drilled a 5 mm radius through-hole via native sheet, OCCT volume and history")
        }

        try store.replace(Example.bridge.project())
        try await pause(410)
        try await activate("Simulation",in:window,role:"AXButton")
        try await pause(420)
        guard let host = window.contentView.flatMap(surface),case .truss(let first) = store.study else { throw StudioError("Missing bridge") }
        let point = first.truss.nodes[3].point+first.displacements[3]*store.gain
        let click = store.camera.lens(host.bounds.size.vector).project(V3(point,0))
        try await pointer(host,from:click)
        try require(store.jointIndex==3,"Select loaded joint on the displaced body")
        try await editNumber("Force Y in newtons","-240",in:window)
        guard case .truss(let twice) = store.study else { throw StudioError("No edited truss") }
        try require(abs(twice.displacements[3].y + 0.0001477786618)<1e-12 && abs(twice.reactions[0].y-120)<1e-8,"Truss load scales displacements and reactions")
        try await activate("Add joint",in:window)
        try require(store.study.problem != nil && store.selected?.truss?.nodes.count==14 && store.output.issue(.simulation) != nil,"Disconnected joint must clear stress data")
        try require(store.study.problem?.contains("Joint 14 has no bars")==true,"Actionable disconnected node explanation")
        let markers = store.trussPoints.map { store.camera.lens(host.bounds.size.vector).project(V3($0,0)) }
        try await pointer(host,from:markers[1])
        try require(store.jointIndex==1,"Pick a connected joint in a broken graph")
        try await pointer(host,from:markers[13])
        try require(store.jointIndex==13,"Pick the isolated marker with no mesh")
        try await capture(window,"Disconnected")
        let description = host.accessibilityValue() as? String ?? ""
        try require(description.contains("Joint 14 has no bars") && !description.contains("Displayed displacement"),"Unsolved scene announces the issue instead of a field")
        try await activate("Undo",in:window)
        try require(store.study == .truss(twice),"Recover valid study after disconnected joint")
        print("PASS · picked loaded bridge node, doubled force and response, disconnected-node error, restored study")

        try store.replace(rig)
        try await pause(420)
        try await activate("Verify",in:window)
        try await activate("Optimize",in:window)
        try await waitForSearch(store)
        try await pause(440)
        try await editNumber("Mass ≤ in grams","40",in:window)
        try await waitForSearch(store)
        try require(store.currentSweep?.feasibleCount==0 && store.currentSweep?.best==nil,"A 40 g cap cannot retain a stale winner")
        try await activate("Undo",in:window)
        try await waitForSearch(store)
        try await pause(380)
        try require(store.currentSweep?.feasibleCount==232,"Undo mass constraint")
        try await activate("Save variant",in:window)
        try await activate("Save option",in:window)
        try await activate("Apply",in:window,role:"AXButton")
        try require(abs((store.beam?.mass ?? 0)-0.0433008)<1e-12 && store.project.variants.count==2,"Record and adopt lightest feasible section")
        try await activate("Compare",in:window)
        try require(store.exploration == .compare,"Compare designs")
        try await activate("Simulation",in:window,role:"AXButton")
        try require(store.beam?.input==store.project.variants.last?.input && store.project.parts[0].id==id,"Analysis uses the adopted design")
        print("PASS · changed a search constraint, no stale winner, saved, applied and analyzed the 43.3008 g design")
    }
}
#endif
