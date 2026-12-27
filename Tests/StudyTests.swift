import Foundation

extension Checks {
    @MainActor mutating func studyTests() throws {
        let store = StudioStore()
        let project = store.project
        let initialPart = try checked(store.selected)
        let before = try checked(store.body?.geometry)
        let editorCamera = store.camera
        store.workspace = .simulation
        guard case .beam(let result) = store.study else { throw StudioError("No beam study") }
        check(store.displayed.bodies.count == 1 && store.studyScene != nil,"isolated study")
        let initialStress = result.peakStress
        let shown = try checked(store.displayed.bodies.first)
        let mid = result.input.size.height / 2
        let a = try checked(shown.geometry.mesh.vertices.first)
        near(abs(a.y),mid,"fixed support")
        check(shown.field?.count == shown.geometry.mesh.vertices.count,"per-node field values")
        // A front-facing flange sits forward of the neutral axis when the local
        // section rotates. Picking anywhere along it should return its model x.
        let canvas = V2(980,600)
        for perspective in [false,true] {
            store.camera.angles = .zero
            store.camera.perspective = perspective
            store.fit()
            for phase in [0.0,0.5,1.0] {
                store.animateFrame(phase)
                for ratio in [0.25,0.625,0.875] {
                    let x = ratio*0.24
                    let slope = 10*x*(0.48-x)/(2*result.ei)
                    let delta = 10*x*x*(0.72-x)/(6*result.ei)
                    let angle = atan(store.gain*slope)
                    let point = V3(x-0.12+0.01*sin(angle),0.01*cos(angle)-store.gain*delta,0.019)
                    store.pick(at:store.camera.lens(canvas).project(point),size:canvas)
                    near(store.probe,ratio,"pick material station on rotated flange",absTol:2e-8)
                }
            }
        }
        for shape in Profile.allCases {
            var member = initialPart
            member.size.profile = shape
            member.load = BeamCase(force:10,fraction:0.37)
            let drawn = try Study(part:member).scene(part:member,field:.shear,factor:0)
            let model = try checked(drawn.bodies.first)
            check(model.geometry.mesh.quality.closed,"an interior load does not open the beam mesh")
            let batch = RenderBatch(scene:drawn,selection:member.id,mode:.solid)
            let split = Float((0.37-0.5)*0.24)
            let tolerance:Float = 1e-7
            var beforeEdge = false, afterEdge = false, uniform = true, straddle = false
            for offset in stride(from:0,to:batch.faces.count,by:3) {
                let face = batch.faces[offset..<(offset+3)]
                let xs = face.map { $0.position.x }
                let left = xs.min()! < split-tolerance
                let right = xs.max()! > split+tolerance
                if left && right { straddle = true }
                if xs.contains(where:{ abs($0-split) <= tolerance }) {
                    beforeEdge = beforeEdge || left
                    afterEdge = afterEdge || right
                }
                let color = F4(fieldColor(left ? 1 : 0),2)
                if !face.allSatisfy({ $0.color == color }) { uniform = false }
            }
            check(beforeEdge && afterEdge && !straddle, "rendered mesh breaks at force position \(shape)")
            check(uniform,"shear is constant on each side of a point force \(shape)")
        }
        for field in Field.beamCases {
            store.field = field
            near(store.study.peak(.stress),initialStress*1e-6,"stress independent of displayed field")
            for amount in [0.0,0.3,1.0] {
                store.animateFrame(amount)
                check(store.project == project && store.body?.geometry == before,"animation leaves geometry unchanged")
                check(store.displayed.bodies[0].geometry.mesh.vertices.allSatisfy(\.finite),"finite animation")
            }
        }
        store.actualScale = true
        near(store.gain,1,"true scale")
        store.setLoad("Zero",id:initialPart.id) { $0.force = 0 }
        near(store.study.peak(.stress),0,"zeroed stress")
        near(store.study.maxMotion,0,"zeroed motion")
        check(!store.playing,"animation stopped at zero")
        store.select(project.parts[1].id)
        check(store.studyScene == nil && store.study.problem != nil,"unsupported clears old overlay")
        store.undo()
        check(store.studyScene != nil && store.selected?.id == initialPart.id,"undo restores study")
        store.workspace = .design
        check(store.camera == editorCamera && store.displayed.bodies.count == 22,"restore editor on exit")
        try store.replace(Example.bridge.project())
        store.workspace = .simulation
        let id = try checked(store.selection)
        check(store.study.problem == nil,"bridge study")
        for field in Field.trussCases {
            store.field = field
            let mesh = try checked(store.studyScene?.bodies.first)
            check(mesh.field?.count == mesh.geometry.mesh.vertices.count,"rod field \(field)")
        }
        let screen = V2(920,530)
        for perspective in [false,true] {
            store.camera.perspective = perspective
            store.fit()
            for factor in [0.0,0.5,1.0] {
                store.animateFrame(factor)
                let currentLens = store.camera.lens(screen)
                let markers = store.trussPoints.map { currentLens.project(V3($0,0)) }
                for (i,point) in markers.enumerated() {
                    store.pick(at:point+V2(3,2),size:screen)
                    check(store.jointIndex==i,"pick projected joint in current study")
                }
                for (i,bar) in Truss.warren.bars.enumerated() {
                    store.pick(at:(markers[bar.a]+markers[bar.b])/2,size:screen)
                    check(store.memberIndex==i,"pick projected rod")
                }
            }
        }
        store.updateTruss("Disconnected",id:id) { $0.nodes.append(TrussNode(point:V2(0.55,0.24))) }
        store.fit()
        let orphan = store.camera.lens(screen).project(V3(0.55,0.24,0))
        check(orphan.x>0 && orphan.x<screen.x && orphan.y>0 && orphan.y<screen.y,"framing includes a joint without mesh geometry")
        store.pick(at:orphan,size:screen)
        check(store.jointIndex==13 && store.study.problem != nil,"select disconnected node with no active solver field")
        store.undo()
        store.updateTruss("Mechanism",id:id) { $0.nodes[0].support = .free }
        check(store.study.problem != nil && store.studyScene?.bodies[0].field == nil,"unstable clears field")
        store.undo()
        check(store.study.problem == nil && store.studyScene?.bodies[0].field != nil,"solver recovery")
        check(fieldColor(-2) == fieldColor(-1) && fieldColor(3) == fieldColor(1) && fieldColor(.nan) == fieldColor(0),"palette endpoints")
    }
}
