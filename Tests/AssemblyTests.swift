import Foundation
import simd

extension Checks {
    @MainActor mutating func assemblyTests() throws {
        let rig = StudioStore()
        rig.workspace = .assembly
        let beam = try checked(rig.selected)
        let tip = try checked(rig.project.parts.first { $0.name == "Tip plate" })
        let weight = try checked(rig.project.parts.first { $0.name == "Test weight" })
        let start = try checked(rig.scene.body(beam.id))
        near(start.frame.origin.y,0.1,"rig initial Y")
        near(start.bounds.low.x,-0.12,"clamped face")
        near(try checked(rig.scene.body(tip.id)).frame.origin.x,0.125,"tip plate at beam end")
        rig.editPart("Length") { $0.size.length += 0.065 }
        near(try checked(rig.body).bounds.low.x,-0.12,"clamp invariant")
        near(try checked(rig.scene.body(tip.id)).frame.origin.x,0.19,"datum follows length")
        near(try checked(rig.scene.body(weight.id)).frame.origin.x,0.19,"hanger follows plate")
        rig.undo()
        let original = rig.project
        let m = rig.scene.mass
        rig.setExplode(0.75)
        check(rig.project == original && !rig.isDirty,"explode is display only")
        near(rig.displayed.mass,m,"exploded mass unchanged")
        check(rig.scene.body(tip.id)?.frame != rig.displayed.body(tip.id)?.frame,"exploded frame")
        rig.toggleSection()
        check(rig.slice != nil && !(rig.slice?.segments.isEmpty ?? true),"cut section")
        rig.workspace = .design
        check(rig.explode == 0 && rig.slice == nil && rig.displayed.generation == rig.scene.generation,"exit clears viewing aids")
        rig.setJoint(Joint(parent:weight.id),keepingWorld:true)
        check(rig.error?.contains("Circular") == true && rig.project == original,"reject joint cycle")
        rig.error = nil
        for target in [tip,weight] {
            rig.align(to:target.id,axis:.x,mode:.centers)
            check(rig.error?.contains("alignment") == true && rig.project == original && !rig.isDirty,
                  "reject alignment to a moving descendant without changing the project")
            rig.error = nil
        }
        rig.setJoint(nil,keepingWorld:true)
        near((try checked(rig.body).frame.origin-start.frame.origin).norm,0,"detach preserves world")
        rig.undo()
        rig.deleteSelected()
        check(rig.project.part(tip.id)?.joint == nil,"deleting parent detaches children")
        near(try checked(rig.scene.body(weight.id)).frame.origin.x,0.125,"grandchild preserved")
        rig.undo()
        check(rig.project == original,"delete undone")

        var parent = Part.make(.plate)
        parent.pose = Pose(origin:V3(1,2,0),angles:V3(0,0,.pi/2))
        var child = Part.make(.block)
        child.pose.origin = V3(0.1,0.2,0)
        child.joint = Joint(parent:parent.id,kind:.slider,axis:.y,value:0.03)
        var pair = Project(title:"Joint test",parts:[child,parent])
        let simulation = StudioStore(initial:pair)
        let place = try checked(simulation.body)
        near((place.frame.origin - V3(0.77,2.1,0)).norm,0,"rotated slider")
        simulation.moveWorld(V3(0.2,0.3,0.4))
        near((try checked(simulation.body).frame.origin - V3(0.2,0.3,0.4)).norm,0,"move in world")
        simulation.undo()
        simulation.editPart("Hinge") {
            $0.joint = Joint(parent:parent.id,kind:.hinge,axis:.z,value:.pi/2)
        }
        near((try checked(simulation.body).frame.origin - V3(0.9,1.8,0)).norm,0,"hinge position")
        simulation.align(to:parent.id,axis:.x,mode:.after)
        near(try checked(simulation.body).bounds.low.x,try checked(simulation.scene.body(parent.id)).bounds.high.x,"flush surface")
        for axis in Axis.allCases {
            for mode in AlignMode.allCases {
                simulation.align(to:parent.id,axis:axis,mode:mode)
                let u = try checked(simulation.body).bounds, v = try checked(simulation.scene.body(parent.id)).bounds
                check(simulation.error == nil,"permitted alignment of a child to its parent")
                let index = axis.index
                switch mode {
                case .centers: near(u.center[index],v.center[index],"midpoints agree")
                case .flushLow: near(u.low[index],v.low[index],"minima agree")
                case .flushHigh: near(u.high[index],v.high[index],"maxima agree")
                case .after: near(u.low[index],v.high[index],"lower face to upper face")
                case .before: near(u.high[index],v.low[index],"upper face to lower face")
                }
            }
        }
        pair.parts[0].joint?.parent = UUID()
        rejects("missing parent") { try pair.validate() }

        let base = Frame(basis:Axis.x.rotation(0.2),origin:V3(0.2,0,0))
        let axis = Pattern(kind:.circular,axis:.z,count:4,step:.pi/2,pivot:V3(0.1,0,0))
        let list = axis.frames(base)
        near((list[1].origin-V3(0.1,0.1,0)).norm,0,"circular pivot")
        near((list[1].vector(Axis.x.unit)-Axis.y.unit).norm,0,"world pattern orientation")
        var duplicate = axis
        duplicate.count = 5
        rejects("circular overlap") { try duplicate.validate() }
        var p = Part.make(.beam)
        for profile in Profile.allCases {
            p.size.profile = profile
            p.pose = Pose(origin:V3(1,0.01,0.02))
            p.pattern = Pattern(kind:.mirror,axis:.x)
            let doc = Project(title:"Mirror",parts:[p])
            let model = try Scene.evaluate(doc)
            check(model.bodies.count == 2 && model.bodies[1].frame.reflected,"reflected instance")
            let other = model.bodies[1]
            check(other.geometry.mesh.transformed(other.frame).quality.closed,"mirrored winding")
            near(model.mass,2*model.bodies[0].mass,"pattern mass")
            near(try checked(model.center).x,0,"symmetric centroid")
            if profile == .solid && CommandLine.arguments.contains("--kernel") {
                let step = try SolidKernel.step(doc,scene:model)
                check(step.count > 1000,"mirrored STEP")
            }
            p.pattern = Pattern(kind:.linear,axis:.z,count:4,pitch:0.05)
            let line = try Scene.evaluate(Project(title:"Linear",parts:[p]))
            for reversed in [false,true] {
                let section = Slice.section(line,cut:CutPlane(axis:.x,fraction:0.387,reversed:reversed))
                near(section.area,4*p.size.section.area,"cut \(profile) section")
            }
            near(line.bodies[3].frame.origin.z,0.17,"linear pitch")
        }
    }
}
