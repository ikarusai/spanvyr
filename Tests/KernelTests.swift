import Foundation

extension Checks {
    mutating func kernelTests() throws {
        let ids = [UUID(),UUID(),UUID(),UUID()]
        let order = try dependencyOrder(ids,[ids[0]:[ids[2],ids[1]],ids[1]:[ids[2]],ids[2]:[ids[3]]])
        check(order == [ids[3],ids[2],ids[1],ids[0]],"diamond dependency")
        rejects("dependency cycle") { try dependencyOrder(ids,[ids[0]:[ids[1]],ids[1]:[ids[0]]]) }
        rejects("missing dependency") { try dependencyOrder(ids,[ids[1]:[UUID()]]) }
        var block = Part.make(.block)
        block.size = Dimensions(length:0.02,width:0.012,height:0.01)
        var tool = block
        tool.id = UUID()
        tool.pose.origin.x = 0.01
        tool.hidden = true
        var target = block
        target.stack = [Feature(kind:.subtract,operand:tool.id)]
        var doc = Project(title:"Solid",parts:[target,tool])
        try doc.validate()
        check(doc.constructionIDs == [tool.id],"tool tagged")
        doc.parts[0].stack[0].suppressed = true
        check(doc.constructionIDs.isEmpty, "suppression releases tool mass")
        let basic = try Scene.evaluate(doc)
        near(basic.mass,2*2400e-9*2700,"both solids count")
        var invalid = doc
        invalid.parts.removeLast()
        rejects("suppressed dangling reference") { try invalid.validate() }
        invalid = doc
        invalid.parts[1].stack = [Feature(kind:.intersect,operand:target.id)]
        rejects("cyclic solids") { try invalid.validate() }
        doc.parts[0].stack[0].suppressed = false
        let plan = try SolidPlan.make(doc,frames:doc.resolvedFrames())
        check(plan.sources.map(\.id) == [tool.id,target.id],"kernel tool before use")
        check(try ProjectFile.decode(ProjectFile.data(doc)) == doc,"feature roundtrip")
        var moved = doc
        moved.parts[1].pose.origin.x = 0.005
        check(try SolidPlan.make(moved,frames:moved.resolvedFrames()) != plan,"relative dependency changed")
        var materialEdit = doc
        materialEdit.parts[0].material = .pla
        check(try SolidPlan.make(materialEdit,frames:materialEdit.resolvedFrames()) == plan,"material keeps CAD cache")
        guard CommandLine.arguments.contains("--kernel") else { return }
        try require(SolidKernel.available, "FreeCAD required for --kernel")
        let original = try Scene.evaluate(doc,previous:basic)
        near(original.mass,1200e-9*2700,"tool exclusion")
        near(original.production[0].geometry.properties.centroid.x,-0.005,"subtraction centroid")
        let edited = try Scene.evaluate(moved,previous:original)
        near(edited.mass,600e-9*2700,"moved cutter regenerates")
        let reset = try Scene.evaluate(Project(title:"New",parts:[block]),previous:edited)
        near(reset.mass,2400e-9*2700,"no stale shape after removing stack")

        let pi = Double.pi
        var examples = [Part](), volumes = [Double]()
        for operation in [FeatureKind.fillet,.chamfer,.shell,.hole,.union,.intersect] {
            var p = block
            p.id = UUID()
            p.stack = [Feature(kind:operation,amount:0.001,operand:operation.boolean ? tool.id : nil)]
            examples.append(p)
            switch operation {
            case .fillet: volumes.append(2400-10*(4-pi))
            case .chamfer: volumes.append(2380)
            case .shell: volumes.append(780)
            case .hole: volumes.append(2400-10*pi)
            case .union: volumes.append(3600)
            case .intersect: volumes.append(1200)
            case .subtract: break
            }
        }
        examples.append(tool)
        volumes.append(2400)
        for kind in [FormKind.loft,.revolve,.sweep] {
            var p = Part.make(.sketch)
            p.size.width = 0.012
            p.sketch = Sketch(entities:[SketchEntity(kind:.rectangle,start:V2(-0.01,-0.005),end:V2(0.01,0.005))])
            p.form = Form(kind:kind,radius:0.06,angle:pi/2,scale:0.5)
            examples.append(p)
            volumes.append(kind == .loft ? 1400 : 200 * pi * 30)
        }
        let batch = Project(title:"CAD checks",parts:examples)
        let complete = try Scene.evaluate(batch)
        for (i,body) in complete.bodies.enumerated() {
            near(body.geometry.properties.volume*1e9,volumes[i],"CAD volume \(i)",relTol:1e-7)
            check(body.geometry.mesh.quality.closed,"CAD topology \(i)")
        }
        let step = try SolidKernel.step(batch,scene:complete)
        check(String(decoding:step.prefix(13),as:UTF8.self).hasPrefix("ISO-10303-21;"),"STEP header")
        var miss = block
        miss.stack = [Feature(kind:.hole,offset:V2(0.5,0.5))]
        rejects("kernel no-op hole") { try Scene.evaluate(Project(title:"Miss",parts:[miss])) }
        print("PASS · Native ↔ OCCT feature regeneration and STEP")
    }
}

extension Checks {
    @MainActor mutating func asyncKernelTests() async throws {
        guard CommandLine.arguments.contains("--kernel") else { return }
        let store = StudioStore(initial:Example.blank.project())
        store.add(.block)
        let block = store.project
        let id = try checked(store.selection)
        let hole = Feature(kind:.hole,amount:0.005)
        store.applyFeature(hole,to:id)
        check(store.busy != nil && store.project == block, "pending solid transaction")
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".spanvyr")
        defer { try? FileManager.default.removeItem(at:temporary) }
        let prior = Example.coupon.project()
        try ProjectFile.save(prior,to:temporary)
        var permissionRequested = false
        rejects("avoid stale save during rebuild") { try store.save(to:temporary) }
        rejects("avoid racing open during rebuild") { try store.open(temporary) { permissionRequested = true; return true } }
        check(try !permissionRequested && ProjectFile.load(temporary) == prior && store.fileURL == nil && store.isDirty,
              "a pending rebuild cannot replace the prior file or enter the save prompt")
        store.cancelRebuild()
        try await Task.sleep(for:.milliseconds(180))
        check(store.busy == nil && store.project == block && store.error == nil, "cancel preserves part")
        store.applyFeature(hole,to:id)
        try await waitForKernel(store)
        check(store.error == nil && store.history.canUndo, "hole accepted")
        let expected = 0.04 * (0.04*0.04 - Double.pi*0.005*0.005)
        near(try checked(store.body?.geometry.properties.volume),expected,"asynchronous solid volume")
        let result = store.project
        store.undo()
        check(store.project == block && store.busy == nil, "undo CAD")
        store.redo()
        check(store.project == result && store.busy == nil, "redo with stored solid cache")
        var bad = hole
        bad.offset = V2(0.12,0)
        let before = store.history.past.count
        store.applyFeature(bad,to:id)
        try await waitForKernel(store)
        check(store.error?.contains("misses") == true && store.project == result && store.history.past.count == before, "failure rolls back")
        store.error = nil
        try store.present(Example.flange.project(),url:nil)
        try await waitForKernel(store)
        check(store.error == nil && store.selected?.stack.count == 6,"open six-feature part")
        let removed = (4 - Double.pi)*100 + Double.pi * (256 + 4*25)
        near(try checked(store.body?.geometry.properties.volume) * 1e9,(120*75-removed)*12,"six-feature analytic volume")
        let cache = store.scene.cache
        store.editPart("Move") { $0.pose.origin.x = 0.15 }
        check(store.busy == nil && cache?.plan == store.scene.cache?.plan,"rigid move preserves kernel cache")
        store.editPart("Suppress") { $0.stack[1].suppressed = true }
        try await waitForKernel(store)
        near(try checked(store.body?.geometry.properties.volume)*1e9,(120*75-removed+Double.pi*256)*12,"suppress bore")
        // Aligning the union's centre to the tool would move the union boundary.
        // The tempting 7.5 mm translation only brings the centre to 11.25 mm,
        // short of its 15 mm target. Reject that partial alignment after the rebuild.
        var joined = Part.make(.block), tool = Part.make(.block)
        tool.pose.origin.x = 0.015
        tool.hidden = true
        joined.stack = [Feature(kind:.union,operand:tool.id)]
        let original = Project(title:"Coupled alignment",parts:[joined,tool])
        try store.present(original,url:nil)
        try await waitForKernel(store)
        near(try checked(store.body).bounds.center.x,0.0075,"initial union centre")
        store.align(to:tool.id,axis:.x,mode:.centers)
        try await waitForKernel(store)
        check(store.error?.contains("alignment") == true && store.project == original && !store.history.canUndo,
              "post-rebuild alignment failure leaves the old model and history intact")
        near(try checked(store.body).bounds.center.x,0.0075,"union bounds unchanged on failure")
    }
}

@MainActor func waitForKernel(_ store: StudioStore) async throws {
    for _ in 0..<650 {
        if store.busy == nil { return }
        try await Task.sleep(for:.milliseconds(40))
    }
    throw StudioError("Timeout waiting for CAD transaction")
}
