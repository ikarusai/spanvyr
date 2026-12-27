import Foundation
import simd

private extension Data {
    mutating func addLE<T:FixedWidthInteger>(_ n:T) {
        var value = n.littleEndian
        Swift.withUnsafeBytes(of:&value) { append(contentsOf:$0) }
    }
    mutating func vector32(_ v:V3) {
        for i in 0..<3 { addLE(Float(v[i]).bitPattern) }
    }
}

/// These formats store no enforceable physical unit. Coordinates use millimetres throughout.
enum MeshExport {
    private static func placed(_ body:Body) throws -> Mesh {
        let mesh = body.geometry.mesh.transformed(body.frame)
        try mesh.validate()
        try require(mesh.quality.closed,"The mesh for \(body.part.name) is open, degenerate or inconsistently oriented.")
        return mesh
    }

    static func stl(_ bodies:[Body]) throws -> Data {
        let count = bodies.reduce(0) { $0+$1.geometry.mesh.faces.count }
        try require(count>0 && count<=240_000,"STL needs between 1 and 240,000 triangles.")
        var bytes = Data(capacity:84+50*count)
        bytes.append(contentsOf:"IKARUS SPANVYR | millimetres | separate shells | undeformed".utf8)
        bytes.append(Data(repeating:0,count:80-bytes.count))
        bytes.addLE(UInt32(count))
        for body in bodies {
            try Task.checkCancellation()
            let mesh = try placed(body)
            // Derive normals from the same rounded points that a reader sees.
            let xyz = mesh.vertices.map { V3(SIMD3<Float>($0 * 1000)) }
            for f in mesh.faces {
                let a = xyz[f.x], b = xyz[f.y], c = xyz[f.z]
                let cross = simd_cross(b-a,c-a)
                let original = simd_cross(mesh.vertices[f.y]-mesh.vertices[f.x],mesh.vertices[f.z]-mesh.vertices[f.x])
                try require(cross.finite && simd_dot(cross,original)>0 && abs(cross.norm/(original.norm*1e6)-1)<0.03,
                            "32-bit STL rounding distorts a triangle. Export in component coordinates or use OBJ.")
                bytes.vector32(cross/cross.norm)
                bytes.vector32(a)
                bytes.vector32(b)
                bytes.vector32(c)
                bytes.addLE(UInt16(0))
            }
        }
        return bytes
    }

    static func obj(_ bodies:[Body]) throws -> Data {
        try require(!bodies.isEmpty,"Choose at least one component for OBJ.")
        var data = Data("# IKARUS SPANVYR\n# coordinates in millimetres, Y up, undeformed\n".utf8)
        var first = 1
        for (index,body) in bodies.enumerated() {
            try Task.checkCancellation()
            let mesh = try placed(body)
            var block = "# source \(body.part.id.uuidString) instance \(body.instance+1)\no part_\(index+1)\n"
            for p in mesh.vertices {
                block += "v \(p.x*1000) \(p.y*1000) \(p.z*1000)\n"
            }
            for t in mesh.faces { block += "f \(t.x+first) \(t.y+first) \(t.z+first)\n" }
            data.append(contentsOf:block.utf8)
            first += mesh.vertices.count
        }
        return data
    }
}
