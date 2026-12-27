import Foundation
import simd

extension Checks {
    mutating func sketchTests() throws {
        // An A→B line fixes its length, the second turns left, the third runs back from B at equal length.
        let l = SketchDraft.bracket()
        let lProps = try l.sketch.extruded(depth:l.depth).properties
        let lower = 70.0 * 16.0, upper = 18.0 * 40.0
        near(lProps.centroid.x*1000, -26*upper/(lower+upper), "L weighted centroid X")
        near(lProps.centroid.y*1000, (-20*lower+8*upper)/(lower+upper), "L weighted centroid Y")
        near(lProps.volume*1e9, (lower+upper)*18, "L extrusion volume")
        var input = SketchDraft()
        let board = V2(640,480)
        input.finishStroke(from:V2(321,242),to:V2(321,242),size:board)
        check(input.pending == .zero, "two tap mode and snap")
        input.finishStroke(from:V2(411,244),to:V2(411,244),size:board)
        input.finishStroke(from:V2(400,130),to:V2(400,130),size:board)
        input.close()
        check(input.validLoop?.count == 3, "click to draw and close")
        input.removeLast()
        check(input.validLoop == nil && input.sketch.entities.count == 2, "remove closing stroke")
        input = SketchDraft()
        input.tool = .rectangle
        input.finishStroke(from:V2(190,110),to:V2(392,379),size:board)
        check(input.validLoop?.count == 4,"drag rectangle")
        input.fit()
        let first = try checked(input.sketch.entities.first?.start)
        near((input.point(input.screen(first,size:board),size:board) - first).norm,0,"sketch view transform")
        let a = SketchEntity(kind:.line,start:.zero,end:V2(0.02,0),direction:.horizontal,fixedLength:0.04)
        let b = SketchEntity(kind:.line,start:.zero,end:V2(0.012,0),joinPrevious:true,direction:.normal,reference:a.id,fixedLength:0.03)
        let c = SketchEntity(kind:.line,start:.zero,end:V2(0.01,0.02),joinPrevious:true,direction:.parallel,reference:a.id,reverse:true,sameLength:true)
        let d = SketchEntity(kind:.line,start:.zero,end:V2(0.02,0),joinPrevious:true,closesLoop:true)
        var s = Sketch(entities:[a,b,c,d])
        let resolved = try s.solve()
        near((resolved[0].end - resolved[1].start).norm,0,"coincidence")
        near((resolved[1].end - V2(0.04,0.03)).norm,0,"perpendicular dimension")
        near(resolved[2].length,0.04,"equal length")
        near((resolved[2].end - V2(0,0.03)).norm,0,"reversed parallel")
        let profile = try ProfileMetrics(s.outline())
        near(profile.area,0.0012,"rectangular area")
        near(profile.centroid.x,0.02,"profile centroid X")
        near(profile.centroid.y,0.015,"profile centroid Y")
        near(profile.ix * 1e12,90000,"profile Ix")
        near(profile.iy * 1e12,160000,"profile Iy")
        let body = try s.extruded(depth: 0.01)
        near(body.properties.volume*1e9,12000,"extrude volume")
        near(body.properties.surface*1e6,3800,"extrude surfaces")
        near(body.mesh.quality.volume*1e9,12000,"oriented prism")
        near(body.properties.centroid.y,0.015,"extrude centroid")
        s.entities[0].fixedLength = 0.05
        near(try ProfileMetrics(s.outline()).area,0.0015,"dimension drives geometry")
        s.entities[1].reference = c.id
        rejects("forward constraint") { try s.solve() }
        s.entities = [a,b,c]
        rejects("open chain") { try s.outline() }
        s.entities = [a,b,c,d]
        s.entities[1].joinPrevious = false
        rejects("gap") { try s.outline() }
        s.entities[1] = b
        s.entities[1].sameLength = true
        rejects("two length drivers") { try s.solve() }
        s.entities = [a,a]
        rejects("duplicate entity IDs") { try s.solve() }
        rejects("bowtie") { try validateLoop([V2(0,0),V2(1,1),V2(1,0),V2(0,1)]) }
        rejects("edge touch") { try validateLoop([V2(0,0),V2(3,0),V2(3,2),V2(1,0),V2(0,1)]) }
        rejects("backtracking") { try validateLoop([V2(0,0),V2(3,0),V2(2,0),V2(1,1),V2(0,2)]) }
        for (rise,center,r) in [(10.0,0.0,10.0),(-10,0,10),(5,-7.5,12.5),(20,7.5,12.5)] {
            let arc = SketchEntity(kind:.arc,start:V2(-0.01,0),end:V2(0.01,0),rise:rise/1000)
            let closing = SketchEntity(kind:.line,start:arc.end,end:arc.start,joinPrevious:true,closesLoop:true)
            let loop = Sketch(entities:[arc,closing])
            let path = arc.points
            for point in path {
                near((point*1000-V2(0,center)).norm,r,"circle through arc samples",absTol:1e-10)
            }
            if abs(rise) == 10 {
                near(path[path.count/2].y*1000,rise,"signed sagitta")
                near(try ProfileMetrics(loop.outline()).area * 1e6,Double.pi*50,"semicircle chord error",relTol:0.001)
            }
            let solid = try loop.extruded(depth:0.02)
            check(solid.mesh.quality.closed,"curved prism closed")
            near(solid.mesh.quality.volume,solid.properties.volume,"arc prism volume")
        }
        let circle = Sketch(entities:[SketchEntity(kind:.circle,start:.zero,end:V2(0.01,0))])
        near(try ProfileMetrics(circle.outline()).area*1e6,Double.pi*100,"circle sampled",relTol:0.001)
        let hex = Sketch(entities:[SketchEntity(kind:.polygon,start:.zero,end:V2(0.01,0))])
        near(try ProfileMetrics(hex.outline()).area*1e6,150*sqrt(3.0),"hexagon area")
        var p = Part.make(.sketch)
        p.sketch = circle
        var doc = Project(title:"Profile",parts:[p])
        let scene = try Scene.evaluate(doc)
        doc.parts[0].sketch = hex
        let next = try Scene.evaluate(doc, previous:scene)
        check(scene.bodies[0].mass > next.bodies[0].mass,"profile cache invalidation")
        check(try ProjectFile.decode(ProjectFile.data(doc)) == doc,"sketch round trip")
    }
}
