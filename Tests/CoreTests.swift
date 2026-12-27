import Foundation
import simd

extension Checks {
    mutating func geometryTests() throws {
        for (raw, expected) in [("1,25",1.25),("−.5",-0.5),("+0.25",0.25),(" -2 ",-2.0)] {
            check(parseEntry(raw) == expected, "accept \(raw)")
        }
        for raw in ["12.3.4","3mm","2e3","--1","2 000","1,234.56","nan",".",",",String(repeating:"0",count:25)] {
            check(parseEntry(raw) == nil, "reject \(raw)")
        }
        check(entryLabel(38.nextUp) == "38" && entryLabel(-0.0) == "0","field hides conversion noise")
        check(entryLabel((-0.029+0.03)*1000)=="1","generated joint conversion noise")
        check(entryLabel(100.nextDown) != "100","a point close to the end is not at the end")
        check(entryLabel(-1e-14) == "-0.00000000000001","small signed number")
        check(entryLabel(.nan) == "—" && magnitude(.infinity) == "—","nonfinite formatter guard")
        check(entryLabel(1e-30) != "0","extreme imported load stays visible")
        for text in ["0.1","0.30000000000000004","38","-0.00321","0.00000000000001",
                     ".00000000000000000000001","-.0000000000000000000001","-0.00000000123456789123",
                     "99.99999999999999","-999999.123456789","123456789.123456789"] {
            let n = try checked(parseEntry(text))
            let shown = entryLabel(n)
            check(shown.utf8.count <= 24,"within editable limit")
            near(try checked(parseEntry(shown)),n,"entry round trip "+text,absTol:0,relTol:1e-14)
            check(loadLabel(n) != "0","nonzero load shown "+text)
        }
        for n in [1e-19.nextDown,(-1e-16).nextUp,0.00000012345678912345678] {
            let label = entryLabel(n)
            check(label.utf8.count<=24 && parseEntry(label) != nil,"rounding near input limit")
            near(try checked(parseEntry(label)),n,"survives decimal expansion",absTol:0,relTol:1e-14)
        }
        let corners = [V2(2,3),V2(5,3),V2(5,4),V2(3,4),V2(3,5),V2(2,5)]
        for sign in [-1.0, 1.0] {
            let p = sign > 0 ? corners : Array(corners.reversed())
            near(polygonArea(p), sign * 4, "signed L area")
            let c = try checked(polygonCentroid(p))
            near(c.x, (3.5 * 3 + 2.5) / 4, "L centroid X")
            near(c.y, (3.5 * 3 + 4.5) / 4, "L centroid Y")
        }
        check(polygonCentroid([V2.zero, V2(1,1), V2(2,2)]) == nil, "collinear centroid")
        let triangles = try triangulate(corners)
        check(triangles.count == 4, "L face count")
        var total = 0.0
        for tri in triangles {
            let a = polygonArea([corners[tri.x], corners[tri.y], corners[tri.z]])
            check(a > 0, "CCW end triangle")
            total += a
        }
        near(total, 4, "L coverage")
        let pi = Double.pi
        for (shape, volume, area) in [(Shape.cylinder, 2000*pi, 600*pi), (.cone, 2000*pi/3, pi*(100+100*sqrt(5.0))),
                                      (.tube, 720*pi, 792*pi), (.sphere, 4000*pi/3, 400*pi),
                                      (.block, 96000.0, 18560.0), (.plate, 96000, 18560)] {
            var p = Part.make(shape)
            p.size = Dimensions(length: 0.2, width: 0.024, height: 0.02, radius: 0.01, wall: 0.002)
            let g = try Primitives.build(p)
            try g.mesh.validate()
            near(g.properties.volume * 1e9, volume, shape.title + " mm³")
            near(g.properties.surface * 1e6, area, shape.title + " mm²")
            let q = g.mesh.quality
            check(q.closed, "\(shape.title) \(q)")
            near(q.volume * 1e9, volume, "display mesh volume", relTol: 0.007)
            near(q.surface * 1e6, area, "display mesh surface", relTol: 0.005)
            if shape == .cone { near(g.properties.centroid.y, -0.005, "cone centroid") }
        }
        for profile in Profile.allCases {
            var p = Part.make(.beam)
            p.size = Dimensions(length: 0.2, width: 0.024, height: 0.018, wall: 0.002, profile: profile)
            let cross: Double, around: Double
            switch profile {
            case .solid: cross = 432; around = 84
            case .box: cross = 432 - 20 * 14; around = 84 + 68
            case .iBeam: cross = 2 * 24 * 2 + 14 * 2; around = 84 + 2 * 22
            }
            for cuts in [1,12,64] {
                let g = try Primitives.build(p, cuts: cuts)
                let q = g.mesh.quality
                check(q.closed, "\(profile) manifold")
                near(q.volume * 1e9, cross * 200, "prism mesh volume")
                near(q.surface * 1e6, around * 200 + 2 * cross, "prism exterior")
                near(g.properties.surface, q.surface, "analytic surface")
                near(g.properties.volume, q.volume, "analytic volume")
            }
        }
        let point = V3(-0.05, 0.01, 0.002)
        for axis in Axis.allCases {
            for degrees in stride(from: -180, through: 180, by: 15) {
                let f = Frame(basis: axis.rotation(Double(degrees) * .pi / 180), origin: V3(0.3,0.12,-0.01))
                near((f.relative(f.point(point)) - point).norm, 0, "world to local")
                near((f.pose.frame.point(point) - f.point(point)).norm, 0, "Euler conversion", absTol: 1e-9)
            }
        }
        let scene = try Scene.evaluate(Example.rig.project())
        check(scene.bodies.count == 22, "rig component count \(scene.bodies.count)")
        let hit = scene.picking(Ray(eye: V3(0,0.1,0.4), direction: V3(0,0,-1)))
        check(hit?.id == scene.bodies[0].part.id, "pick beam")
        near(hit?.point.z ?? -1, 0.002, "pick web front")
        check(scene.picking(Ray(eye: V3(1,1,1), direction: V3(0,0,-1))) == nil, "pick empty space")
        check(scene.mass > 0 && scene.center != nil, "assembly mass")
        var mesh = scene.bodies[0].geometry.mesh
        mesh.faces.removeLast()
        check(!mesh.quality.closed && mesh.quality.openEdges == 3, "detect missing triangle")
        mesh.faces.append(Tri(1,1,1))
        check(mesh.quality.degenerate == 1, "detect degeneracy")
        mesh.faces.append(Tri(9,8,10000000))
        rejects("mesh bounds") { try mesh.validate() }
    }

    mutating func documentTests() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for example in Example.allCases {
            let sample = example.project()
            let data = try ProjectFile.data(sample)
            check(try ProjectFile.decode(data) == sample, "round trip \(sample.title)")
            let url = dir.appendingPathComponent("document.spanvyr")
            try ProjectFile.save(sample, to: url)
            check(try ProjectFile.load(url) == sample, "file round trip")
            check(try ProjectFile.data(ProjectFile.load(url)) == data, "deterministic encoding")
            rejects("truncated JSON") { try ProjectFile.decode(data.dropLast()) }
        }
        rejects("bad header") { try ProjectFile.decode(Data(#"{"version":77}"#.utf8)) }
        rejects("limit") { try ProjectFile.decode(Data(repeating: 0, count: ProjectFile.maxBytes + 1)) }
        var project = Example.rig.project()
        project.parts.append(project.parts[0])
        rejects("duplicate ID") { try project.validate() }
        project.parts.removeLast()
        for v in [0.0, -.infinity, .infinity, .nan, 10.1, -1] {
            project.parts[0].size.height = v
            rejects("invalid geometry") { try project.validate() }
        }
        var tube = Part.make(.tube)
        tube.size.wall = tube.size.radius
        rejects("filled tube") { try tube.validate() }
        var history = History<Int>()
        history.record(old: 0, action: "Drag", key: "X")
        history.record(old: 1, action: "Drag", key: "X")
        check(history.undo(current: 2) == 0, "undo one gesture")
        check(history.redo(current: 0) == 2, "redo gesture")
        history.record(old: 2, action: "Drag", key: "X")
        check(history.undo(current: 3) == 2, "separate drag after redo")
        history.record(old: 2, action: "Edit")
        check(!history.canRedo, "branch clears future")
        for n in 0..<100 { history.record(old: n, action: "Step") }
        check(history.past.count == 60, "history bounded")
    }
}

func checked<T>(_ value: T?) throws -> T {
    guard let value else { throw StudioError("Required fixture missing") }
    return value
}
