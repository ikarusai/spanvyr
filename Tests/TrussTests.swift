import Foundation
import simd

extension Checks {
    mutating func trussTests() throws {
        var p = Part.make(.truss)
        p.truss = .triangle
        p.size.radius = 0.003
        p.material = .steel
        let s = try TrussSolution(p)
        let area = Double.pi * 9e-6
        let ea = area*200e9
        // Method of joints. Top-to-bottom diagonals each push up with a vertical component P/2.
        // Unit-load work includes extension of the bottom bar, whose roller end can move in X.
        near(s.reactions[0].x,0,"left horizontal")
        near(s.reactions[0].y,50,"left vertical")
        near(s.reactions[1].y,50,"right vertical")
        near(s.members[0].force,50,"tie tension")
        near(s.members[1].force,-100/sqrt(2.0),"left compression")
        near(s.members[2].force,-100/sqrt(2.0),"right compression")
        near(s.members[0].stress,50/area,"tie stress")
        near(s.members[1].strain,-100/(sqrt(2.0)*ea),"diagonal strain")
        near(s.displacements[1].x,10/ea,"roller slip")
        near(s.displacements[2].x,5/ea,"apex horizontal")
        near(s.displacements[2].y,-10*(sqrt(2.0)+0.5)/ea,"apex vertical")
        near(s.mass,7850*area*(0.2+0.2*sqrt(2.0)),"bar mass")
        let g = try Primitives.build(p)
        near(g.properties.mass(p.material),s.mass,"member sum property")
        check(g.mesh.quality.closed,"truss rod topology")
        p.size.radius *= 2
        let thick = try TrussSolution(p)
        near(thick.peakDisplacement,s.peakDisplacement/4,"area scaling")
        near(thick.peakStress,s.peakStress/4,"stress scaling")
        near(thick.mass,s.mass*4,"mass scaling")
        p.truss?.nodes[2].load = .zero
        let unloaded = try TrussSolution(p)
        check(unloaded.peakDisplacement == 0 && unloaded.peakStress == 0,"zero load")
        p.truss?.nodes[1].support = .free
        rejects("unrestrained motion") { try TrussSolution(p) }
        p.truss?.nodes[1].support = .rollerX
        rejects("wrong roller direction") { try TrussSolution(p) }
        p.truss = .triangle
        p.truss?.bars.removeLast()
        rejects("missing member mechanism") { try TrussSolution(p) }
        p.truss = .triangle
        p.truss?.bars.append(TrussBar(1,0))
        rejects("duplicate bar") { try p.validate() }
        p.truss = .triangle
        p.truss?.nodes[0].point = V2(0.1,0)
        rejects("zero length") { try p.validate() }
        p.truss = .triangle
        p.truss?.bars[0].a = -1
        rejects("negative node index") { try p.validate() }
        p.truss = .triangle
        p.truss?.nodes.append(TrussNode(point:V2(0.22,0.1)))
        rejects("disconnected node") { try TrussSolution(p) }
        check(p.truss?.isolatedNodes == [3],"identify disconnected joint")
        check(Study(part:p).problem?.contains("Joint 4 has no bars") == true,"label the specific missing connection")
        p.truss?.nodes[3].support = .pin
        rejects("even a pinned orphan cannot silently take load") { try TrussSolution(p) }
        p.truss?.bars = [TrussBar(2,1),TrussBar(-1,0)]
        check(p.truss?.isolatedNodes == [0,3],"ignore invalid bars for diagnostics")
        p.truss?.bars = []
        check(p.truss?.isolatedNodes == [0,1,2,3],"isolated joints in index order")
        p.truss = .warren
        let warren = try TrussSolution(p)
        near(warren.reactions[0].y,60,"bridge left reaction",absTol:1e-9)
        near(warren.reactions[6].y,60,"bridge right reaction",absTol:1e-9)
        check(warren.members.count == 23 && warren.displacements.count == 13,"Warren topology")
        for i in 0..<13 {
            p.truss = .warren
            p.truss?.nodes[i].load = V2(Double(i)*2-5,-63)
            let test = try TrussSolution(p)
            var resultant = V2.zero
            var torque = 0.0
            for (j,node) in test.truss.nodes.enumerated() {
                let net = node.load + test.reactions[j]
                resultant += net
                torque += node.point.cross(net)
            }
            near(resultant.norm,0,"vector equilibrium",absTol:1e-8)
            near(torque,0,"torque balance",absTol:1e-8)
            let internalWork = test.members.reduce(0.0) { $0 + $1.force*$1.extensionM }
            let externalWork = zip(test.truss.nodes,test.displacements).reduce(0.0) { $0 + simd_dot($1.0.load,$1.1) }
            near(internalWork,externalWork,"truss energy")
        }
    }
}
