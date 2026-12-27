import Foundation

extension Checks {
    @MainActor mutating func interoperationTests() throws {
        let data = try Data(contentsOf:URL(fileURLWithPath:"Examples/Plate.dxf"))
        let source = String(decoding:data,as:UTF8.self)
        let sketch = try DXF.profile(data)
        near(try sketch.extruded(depth:0.01).properties.volume,8e-6,"DXF area × depth")
        let inches = source.replacingOccurrences(of:"70\n4\n",with:"70\n1\n")
        near(try DXF.profile(Data(inches.utf8)).entities[0].length,1.016,"DXF inch conversion")
        for (original,replacement) in [("70\n4\n","70\n0\n"),("70\n1\n","70\n0\n"),("90\n4","90\n5"),("LWPOLYLINE","SPLINE"),("AcDbPolyline","AcDbPolyline\n42\n1"),("EOF",""),("AcDbPolyline","AcDbPolyline\n230\n-1"),("AcDbPolyline","AcDbPolyline\n67\n1")] {
            rejects("DXF "+replacement) { try DXF.profile(Data(source.replacingOccurrences(of:original,with:replacement).utf8)) }
        }
        let reference = Frame(basis:Axis.z.rotation(.pi/2),origin:V3(2,3,4))
        let frame = constructionFrame(reference,normal:.x,offset:0.1)
        near((frame.origin-V3(2,3.1,4)).norm,0,"datum position")
        near(frame.basis.determinant,1,"right handed")
        near(axisAngle(reference,Frame(),axis:.x),90,"axis angle")
        var draft = SketchDraft()
        draft.sketch = sketch
        draft.placingPoints = true
        draft.finishStroke(from:V2(80,65),to:V2(80,65),size:V2(160,130))
        check(draft.sketch.points == [.zero],"construction point snapped")
        check(try draft.sketch.outline() == sketch.outline(),"points keep contour")
        draft.sketch.points = Array(repeating:.zero,count:65)
        rejects("construction point cap") { try draft.sketch.solve() }
        var cone = Part.make(.cone)
        cone.size.height = 0.06
        let points = try Scene.evaluate(Project(title:"Cone",parts:[cone]))
        near(try points.assemblySpan(.x),0.04,"cone base diameter")
        near(try points.assemblySpan(.y),0.06,"cone height")
        cone.pose.angles.z = .pi/4
        cone.hidden = true
        let slanted = try Scene.evaluate(Project(title:"Cone",parts:[cone]))
        near(try slanted.assemblySpan(.x),0.08/sqrt(2),"oblique cone, hidden")
        near(try slanted.assemblySpan(.z),0.04,"oblique cone, perpendicular")
        cone.pose.angles.z = .pi
        near(try Scene.evaluate(Project(title:"Cone",parts:[cone])).assemblySpan(.y),0.06,"reversed cone")
        let doc = Example.fixture.project()
        let scene = try Scene.evaluate(doc)
        let env = Requirement(id:"Full width",part:doc.id,metric:.assemblyX,expected:1000)
        check(CheckResult(env,scene).status == "PASS","fixture world envelope")
        let mixed = try Scene.evaluate(Example.bracket.project())
        check(CheckResult(env,mixed).status == "UNSUPPORTED","no mesh fallback")
        var proposal = Proposal(revision:try doc.revision,part:doc.parts[0].id,field:"wall_mm",value:1.5)
        let text = String(decoding:try jsonBytes(proposal),as:UTF8.self)
        let (candidate,old) = try Proposal.decode(text).preview(in:doc)
        for alternate in [#""value":0,"#, #""\u0076alue" : 8,"#] {
            rejects("duplicate proposal key") { try Proposal.decode("{"+alternate+String(text.dropFirst())) }
        }
        let valid = #"{"name":"ab\"cd{}:xyz","data":[{"x":1},{"x":2}],"a":"b"}"#
        try ProjectFile.rejectDuplicateKeys(Data(valid.utf8))
        for bad in [#"{"k":{"p":2,"p":1}}"#, #"{"id":5,"\u0069d":1}"#, #"{"a": "oops\"#, #"}"#] {
            rejects("duplicate or invalid JSON") { try ProjectFile.rejectDuplicateKeys(Data(bad.utf8)) }
        }
        near(candidate.size.wall,0.0015,"proposal converted")
        near(old,1,"proposal base")
        check(doc.parts[0].size.wall == 0.001,"review is read-only")
        proposal.value = 0
        rejects("invalid proposal") { try proposal.preview(in:doc) }
        proposal.value = 2
        proposal.field = "force_n"
        rejects("proposal cannot edit load") { try proposal.preview(in:doc) }
        proposal.field = "height_mm"
        proposal.revision = "old"
        rejects("stale proposal") { try proposal.preview(in:doc) }
        let store = StudioStore(initial:Example.rig.project())
        let block = store.project.parts[1].id
        store.select(block)
        for mode in Workspace.allCases {
            store.workspace = mode
            check(store.selection == block,"Non-beam selection preserved in "+mode.rawValue)
        }
        store.workspace = .design
        check(store.project.version == 1,"legacy format retained")
        store.transact("Add tests") { $0.project.requirements = doc.requirements }
        check(store.project.version == 2,"format upgrades on IDE edit")
        store.undo()
        check(store.project.version == 1,"format upgrade undo")
    }
}
