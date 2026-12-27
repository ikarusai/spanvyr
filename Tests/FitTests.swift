import Foundation

extension Checks {
    mutating func fitTests() throws {
        func audit(_ parts:[Part],_ gap:Double=0,_ kernel:Bool=false) throws -> FitAudit {
            let project = Project(title:"Inspect",parts:parts)
            return try FitAudit(project,Scene.evaluate(project),options:FitOptions(minimum_mm:gap,kernel:kernel))
        }
        var left = Part.make(.block)
        left.size = Dimensions(length:0.01,width:0.01,height:0.01)
        var right = left
        right.id = UUID()
        right.hidden = true
        for (origin,separation,volume) in [(V3(0,0,0),0.0,1000.0),(V3(8,0,0),0,200),(V3(10,0,0),0,0),
                                            (V3(13,14,0),5,0),(V3(13,14,-22),13,0),(V3(-9,8,7),0,6)] {
            right.pose.origin = origin/1000
            let report = try audit([left,right])
            let pair = report.pairs[0]
            near(pair.common_mm3 ?? -1,volume,"box intersection")
            near(pair.gap_mm ?? -1,separation,"box gap")
            check(report.instances[1].hidden && report.status == (volume > 0 ? "FAIL":"PASS"),"hidden parts included")
        }
        right.pose.origin = V3(0.01,0,0)
        let outer = Bounds(low:V3(repeating:-10),high:V3(repeating:10))
        for side in [-1.0,1.0] {
            let pos = 5*side
            var inner = Bounds(low:V3(pos-1,-2,-3),high:V3(pos+1,2,3))
            let section = try checked(BoxOverlap(outer,inner))
            near(section.moveBToContact_mm,6*side,"nested interval needs motion to outer boundary")
            check(section.moveAxis == .x && section.vertical == .y && section.normal == .z,"minimum separation axes")
            let translation = section.moveAxis.unit * section.moveBToContact_mm
            inner.low += translation
            inner.high += translation
            check(BoxOverlap(outer,inner) == nil,"touching after exact translation")
        }
        let rule = Requirement(id:"Zero gap",part:left.id,metric:.clearance,expected:0,tolerance:0.1,other:right.id)
        func status(_ part:Part) throws -> String {
            CheckResult(rule,try Scene.evaluate(Project(title:"Contact",parts:[left,part]))).status
        }
        check(try status(right) == "PASS","zero minimum permits contact")
        var crossing = right
        crossing.pose.origin.x = 0.00999
        check(try status(crossing) == "FAIL","overlap is not a passing zero gap despite tolerance")
        check(try audit([left,right],0.1).insufficient == 1,"positive minimum rejects touching")
        check(try audit([left,right]).touching == 1,"touch allowed by zero minimum")
        check(try audit([left]).status == "UNSUPPORTED","no pair cannot pass")
        rejects("negative gap") { try audit([left,right],-1) }
        right.pose.angles.z = .pi/4
        let unknown = try audit([left,right])
        check(unknown.status == "UNSUPPORTED" && unknown.pairs[0].gap_mm == nil,"overlapping bounds prove nothing")
        right.pose.origin.x = 0.5
        let bound = try audit([left,right],5)
        check(bound.status == "PASS" && bound.pairs[0].gap_mm == nil && (bound.pairs[0].lowerBound_mm ?? 0) > 400,"proven lower bound only")
        left.pattern = Pattern(axis:.x,count:3,pitch:0.008)
        let array = try audit([left])
        check(array.instances.count == 3 && array.overlaps == 2 && array.pairs.count == 3,"self pattern collisions")
        left.pattern = nil
        var ball = Part.make(.sphere)
        ball.size.radius = 0.01
        var small = Part.make(.sphere)
        small.size.radius = 0.005
        let nested = try audit([ball,small])
        near(nested.pairs[0].common_mm3 ?? -1,4 * .pi * 125 / 3,"contained sphere")
        small.size.radius = 0.01
        small.pose.origin.x = 0.01
        near(try audit([ball,small]).pairs[0].common_mm3 ?? -1,2 * .pi * 25 * (10-5.0/3),"two spherical caps")
        check(try audit([ball,Part.make(.truss)]).status == "UNSUPPORTED","truss not solid")
        let doc = Example.gantry.project()
        let scene = try Scene.evaluate(doc)
        let fit = try FitAudit(doc,scene)
        check(fit.pairs.count == 210 && fit.overlaps == 2 && fit.unsupported == 0,"gantry two clashes")
        for pair in fit.pairs where pair.fails {
            near(pair.common_mm3 ?? -1,720,"20 × 36 × 1 clash")
            let overlap = try checked(pair.box)
            near(overlap.moveBToContact_mm,fit.instances[pair.b].name == "Front guide" ? 1 : -1,"guide direction")
            near(overlap.center.x,32,"guide section station")
            check(overlap.moveAxis == .z && overlap.normal == .x && overlap.vertical == .y,"guide section axes")
        }
        check(fit.highlighted(scene,pair:fit.pairs.first,isolated:true).bodies.count == 2 && scene.bodies.count == 21,"isolated pair independent of design")
        var book = doc.parameters!
        try book.restore("Workshop")
        let fixed = try doc.applying(book)
        let geometry = try Scene.evaluate(fixed)
        let clear = try FitAudit(fixed,geometry)
        check(clear.status == "PASS" && clear.overlaps == 0 && clear.touching > 0,"clear gantry with intentional contacts")
        let subset = FitOptions(minimum_mm:1,first:doc.parts[0].id,second:doc.parts[15].id)
        let pair = try FitAudit(fixed,geometry,options:subset)
        near(pair.pairs[0].gap_mm ?? -1,1.5,"guide clearance")
        check(pair.pairs.count == 1 && pair.status == "PASS","restricted pair")
        check(String(decoding:try fit.csv(),as:UTF8.self).split(whereSeparator:\.isNewline).count == 211,"CSV has all pairs")
        if CommandLine.arguments.contains("--kernel") {
            right.pose.origin = .zero
            let rotated = try audit([left,right],0,true)
            check(rotated.overlaps == 1 && rotated.pairs[0].method.contains("OCCT"),"rotated box in OCCT")
            near(rotated.pairs[0].common_mm3 ?? -1,2000*(sqrt(2)-1),"extruded octagonal intersection",absTol:1e-6)
            small.size.radius = 0.002
            small.pose.origin = .zero
            let contained = try audit([left,small],0,true)
            near(contained.pairs[0].common_mm3 ?? -1,4 * .pi * 8 / 3,"kernel containment, positive border distance",absTol:1e-6)
            let cylinder = Part.make(.tube)
            let inHole = try audit([cylinder,small],0,true)
            near(inHole.pairs[0].gap_mm ?? -1,15,"inner tube gap",absTol:1e-6)
            check(inHole.status == "PASS","hole volume is empty space")
            let plate = Example.flange.project().parts[0]
            let bore = try audit([plate,small],0,true)
            near(bore.pairs[0].gap_mm ?? -1,14,"bored plate centre gap",absTol:1e-6)
        }
    }
}
