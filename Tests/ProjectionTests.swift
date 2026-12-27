import Foundation

extension Checks {
    mutating func projectionTests() throws {
        check(DrawingGeometry.uncovered([]) == [0...1],"whole edge")
        check(DrawingGeometry.uncovered([0.6...0.9,0.2...0.7]) == [0...0.2,0.9...1],"overlapping shadow intervals")
        check(DrawingGeometry.uncovered([0...0.5,0.5...1]).isEmpty,"adjacent occluders")
        check(DrawingGeometry.uncovered([0.3...0.5,0...0.7,0.6...0.8]) == [0.8...1],"enclosed intervals")
        rejects("no drawing") { try DrawingGeometry([]) }
        let p = V3(0.12,0.07,0.04)
        check(DrawingView.top.project(p) == V3(0.12,-0.04,0.07),"top orthographic orientation")
        check(DrawingView.right.project(p) == V3(-0.04,0.07,0.12),"right orientation")
        var bar = Part.make(.block)
        bar.size = Dimensions(length:0.08,width:0.006,height:0.01)
        func make(_ parts:[Part]) throws -> DrawingGeometry {
            try DrawingGeometry(Scene.evaluate(Project(title:"Orthogonal",parts:parts)).production)
        }
        let base = try make([bar])
        check(base.views.map(\.view) == [.front,.top,.right],"all views in order")
        check(base.views.map(\.extent) == [V2(0.08,0.01),V2(0.08,0.006),V2(0.006,0.01)],"plane dimensions")
        for v in base.views {
            check(v.lines.count == 4,"no internal diagonal")
            near(v.lines.reduce(0) { $0+($1.b-$1.a).norm }, 2*(v.extent.x+v.extent.y),"rectangle perimeter")
        }
        var occluder = Part.make(.block)
        occluder.size = Dimensions(length:0.02,width:0.01,height:0.04)
        occluder.pose.origin.z = 0.02
        let front = try make([bar,occluder]).views[0]
        check(front.lines.count == 10,"split both occluded horizontal lines")
        near(front.lines.reduce(0) { $0+($1.b-$1.a).norm }*1e3,260,"rear 2 × (80 - 20) + 20 and front 2 × (40 + 20)")
        let repeated = try make([bar,occluder])
        check(repeated.views[0] == front,"deterministic clipping and ordered lines")
        bar.size.length = 0.012
        let hidden = try make([bar,occluder]).views[0]
        check(hidden.lines.count==4,"completely hidden body")
        let pair = try DrawingGeometry(Scene.evaluate(mirroredSpecimen()).production)
        check(pair.views[2].lines.count==4 && pair.views[0].lines.count==8,"mirrored copy depth and winding")
        var sphere = Part.make(.sphere)
        sphere.pose.angles.y = .pi/4
        let sphereDrawing = try make([sphere])
        near(sphereDrawing.bounds.span.x,0.04,"mesh bounds are not transformed box bounds")
        for view in sphereDrawing.views {
            let perimeter = view.lines.reduce(0) { $0+($1.b-$1.a).norm }
            near(perimeter,.pi*0.04,"sphere outline within tessellation",relTol:0.003)
        }
        for example in [Example.rig,.bridge,.bracket,.flange] {
            if example == .flange && !CommandLine.arguments.contains("--kernel") { continue }
            let model = try Scene.evaluate(example.project())
            let start = ProcessInfo.processInfo.systemUptime
            let projection = try DrawingGeometry(model.production)
            let elapsed = ProcessInfo.processInfo.systemUptime-start
            print("Projection · \(example.rawValue) · visible lines \(projection.views.map(\.lines.count)) · \(number(elapsed,places:3)) s")
            check(projection.views.count==3,"3 drawing views")
            for plane in projection.views {
                check(plane.lines.allSatisfy {
                    max(abs($0.a.x),abs($0.b.x)) <= plane.extent.x/2+1e-10 &&
                    max(abs($0.a.y),abs($0.b.y)) <= plane.extent.y/2+1e-10
                },"lines inside dimension envelope")
            }
        }
    }
}
