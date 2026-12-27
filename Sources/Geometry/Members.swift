import Foundation
import simd

extension Truss {
    func geometry(radius: Double, displaced: [V2]? = nil, colors: [F3]? = nil) throws -> (Geometry,[F3]?) {
        try validate()
        let points = displaced ?? nodes.map(\.point)
        try require(points.count == nodes.count && points.allSatisfy(\.finite), "Invalid truss display coordinates.")
        if let colors { try require(colors.count == bars.count, "Member colour mismatch.") }
        var mesh = Mesh()
        var tint: [F3]? = colors == nil ? nil : []
        var total = 0.0, moment = V3.zero
        let area = Double.pi*radius*radius
        for (i,b) in bars.enumerated() {
            let a = points[b.a], z = points[b.b]
            let delta = z - a, h = delta.norm
            try require(h > 1e-9,"Deformed member collapsed. Reduce the display scale.")
            let y = V3(delta.x/h,delta.y/h,0)
            let x = V3(y.y,-y.x,0)
            let frame = Frame(basis:M3(columns:(x,y,Axis.z.unit)),origin:V3((a+z)/2,0))
            let local = Mesh.turned([V2(0,-h/2),V2(radius,-h/2),V2(radius,h/2),V2(0,h/2)], divisions:24)
            if let colors { tint?.append(contentsOf:Array(repeating:colors[i],count:local.vertices.count)) }
            mesh.append(local.transformed(frame))
            let length = self.length(b)
            total += length
            moment += V3((nodes[b.a].point+nodes[b.b].point)/2,0)*length
        }
        let props = Properties(volume:total*area,surface:2 * .pi*radius*total + 2*area*Double(bars.count),
                               centroid:moment/total,source:"Member sum")
        return (Geometry(mesh:mesh,properties:props),tint)
    }
}
