import Foundation
import simd

func mirroredSpecimen() -> Project {
    var p = Part.make(.block)
    p.name = "Paired blocks"
    p.size = Dimensions(length:0.010,width:0.010,height:0.010)
    p.pose.origin = V3(0.020,0,0)
    p.pattern = Pattern(kind:.mirror,axis:.x,count:2)
    p.hidden = true
    return Project(title:"Mirrored 10 mm cubes",parts:[p])
}

extension Checks {
    mutating func exportTests() throws {
        let doc = mirroredSpecimen(), scene = try Scene.evaluate(doc)
        let source = doc.parts[0].id
        let bill = Inventory(scene)
        check(bill.count==2 && bill.lines.count==1 && scene.visible.isEmpty,"hidden copies are produced")
        near(bill.mass,0.0054,"two 2.7 g cubes")
        near(bill.volume*1e9,2000,"bill volume")
        near(bill.surface*1e6,1200,"bill surface")
        near(try checked(bill.center).norm,0,"mirror center")
        let both = try scene.output(.assembly,selected:source)
        let local = try scene.output(.component,selected:source)
        check(local.count == 1 && local[0].frame == Frame(),"one source in local coordinates")
        check(both.count == 2 && both[1].frame.reflected,"reflected output")
        rejects("unknown component") { try scene.output(.component,selected:UUID()) }
        rejects("empty assembly") { try Scene().output(.assembly,selected:nil) }
        rejects("empty STL") { try MeshExport.stl([]) }
        rejects("empty OBJ") { try MeshExport.obj([]) }
        let binary = try MeshExport.stl(both)
        let obj = try MeshExport.obj(both)
        try binary.write(to:URL(fileURLWithPath:"Build/Blocks.stl"))
        try obj.write(to:URL(fileURLWithPath:"Build/Blocks.obj"))
        check(binary.count == 1284,"24 × 50 bytes plus header and count")
        check(Array(binary[80..<84]) == [24,0,0,0],"unsigned little-endian count")
        var volume = 0.0
        var points = [V3]()
        for face in 0..<24 {
            let offset = 84+50*face
            func point(_ index:Int) -> V3 {
                var v = V3.zero
                for j in 0..<3 {
                    let start = offset + index*12 + 4*j
                    var bits:UInt32 = 0
                    for k in 0..<4 { bits |= UInt32(binary[start+k]) << (8*k) }
                    v[j] = Double(Float(bitPattern:bits))
                }
                return v
            }
            let n = point(0), a = point(1), b = point(2), c = point(3)
            near(n.norm,1,"STL unit normal")
            near(simd_dot(n,simd_cross(b-a,c-a)),100,"STL outward normal and triangle area")
            check(binary[offset+48] == 0 && binary[offset+49] == 0,"no binary colour extension")
            points += [a,b,c]
            volume += simd_dot(a,simd_cross(b,c))/6
        }
        near(volume,2000,"STL oriented volume post-reflection")
        check(Bounds.around(points).span == V3(50,10,10),"STL mm units and world locations")
        let lines = String(decoding:obj,as:UTF8.self).split(separator:"\n")
        var vertices = [V3](), objects = 0, faces = 0
        var objVolume = 0.0
        for line in lines {
            let cells = line.split(separator:" ")
            switch cells.first {
            case "o": objects += 1
            case "v": vertices.append(V3(try checked(Double(cells[1])),try checked(Double(cells[2])),try checked(Double(cells[3]))))
            case "f":
                let ix = try cells.dropFirst().map { try checked(Int($0))-1 }
                try require(ix.count == 3 && ix.allSatisfy { vertices.indices.contains($0) },"Global OBJ indices")
                let (a,b,c) = (vertices[ix[0]],vertices[ix[1]],vertices[ix[2]])
                objVolume += simd_dot(a,simd_cross(b,c))/6
                faces += 1
            default: break
            }
        }
        check(objects==2 && faces==24,"OBJ objects and triangles")
        near(objVolume,2000,"OBJ oriented volume")
        near(Bounds.around(vertices).span.x,50,"OBJ mm range")
        var collapsed = Part.make(.block)
        collapsed.size.length = 0.00001
        collapsed.pose.origin.x = 1000
        let tiny = try Scene.evaluate(Project(title:"Precision",parts:[collapsed]))
        rejects("far from origin loses precision") { try MeshExport.stl(tiny.production) }
        check(try MeshExport.obj(tiny.production).count>100,"OBJ handles double precision")
        let rig = try Scene.evaluate(Example.rig.project())
        check(try MeshExport.stl(rig.production).count > 1000,"rig STL")
        let truss = try Scene.evaluate(Example.bridge.project())
        check(try MeshExport.obj(truss.production).count > 1000,"truss OBJ")
        rejects("truss STEP") { try SolidKernel.step(Example.bridge.project(),scene:truss) }
        if CommandLine.arguments.contains("--kernel") {
            let step = try SolidKernel.step(doc,scene:scene)
            try step.write(to:URL(fileURLWithPath:"Build/Blocks.step"))
            let one = try SolidKernel.step(doc,scene:scene,scope:.component,selected:source)
            check(step.count > one.count && one.count > 500,"verified local and mirrored STEP")
        }
    }
}
