import Foundation
import simd

struct FitOptions: Equatable, Codable, Sendable {
    var minimum_mm = 0.0
    var first:UUID?
    var second:UUID?
    var kernel = true
    func validate(_ solids:[Body]) throws {
        try require((0...100000).contains(minimum_mm),"Minimum gap must be in 0–100,000 mm.")
        try require(second == nil || (first != nil && second != first),"Choose two distinct sources.")
        for id in [first,second].compactMap({$0}) {
            try require(solids.contains { $0.part.id == id },"Choose a production component for inspection.")
        }
    }
    func includes(_ a:UUID,_ b:UUID) -> Bool {
        guard let first else { return true }
        guard let second else { return first == a || first == b }
        return (first == a && second == b) || (first == b && second == a)
    }
}

enum FitKind: String, Codable, Sendable, CaseIterable {
    case overlap = "Overlap", tight = "Below limit", unknown = "Unsupported", touch = "Touching", clear = "Clear"
    var order:Int {
        switch self { case .overlap:0; case .tight:1; case .unknown:2; case .touch:3; case .clear:4 }
    }
}

/// A section through two axis-aligned boxes, expressed in world millimetres.
/// The smallest translation to contact is not necessarily the intersection
/// width. In particular, a body can lie entirely inside another.
struct BoxOverlap: Encodable, Sendable {
    let aLow_mm,aHigh_mm,bLow_mm,bHigh_mm:V3
    let common_mm:V3
    let moveAxis:Axis
    let moveBToContact_mm:Double
    var volume:Double { common_mm.x*common_mm.y*common_mm.z }
    var center:V3 { (simd_max(aLow_mm,bLow_mm)+simd_min(aHigh_mm,bHigh_mm))/2 }
    var vertical:Axis {
        let candidates = Axis.allCases.filter { $0 != moveAxis }
        return candidates.min { common_mm[$0.index] < common_mm[$1.index] } ?? .y
    }
    var normal:Axis { Axis.allCases.first { $0 != moveAxis && $0 != vertical } ?? .x }
    init?(_ a:Bounds,_ b:Bounds) {
        let common = simd_min(a.high,b.high) - simd_max(a.low,b.low)
        guard min(common.x,common.y,common.z) > 1e-10 else { return nil }
        aLow_mm = a.low; aHigh_mm = a.high
        bLow_mm = b.low; bHigh_mm = b.high
        common_mm = common
        var best = Double.infinity, direction = Axis.x
        for axis in Axis.allCases {
            let k = axis.index
            for candidate in [a.high[k]-b.low[k],a.low[k]-b.high[k]] where abs(candidate) < abs(best) {
                best = candidate
                direction = axis
            }
        }
        moveAxis = direction
        moveBToContact_mm = best
    }
}

struct FitPair: Encodable, Sendable, Identifiable {
    let a,b:Int
    let kind:FitKind
    let gap_mm:Double?
    let lowerBound_mm:Double?
    let common_mm3:Double?
    let method:String
    var box:BoxOverlap?
    var id:Int { a*512+b }
    var fails:Bool { kind == .overlap || kind == .tight }
    var distanceText:String {
        if let gap_mm { return magnitude(gap_mm,places:5)+" mm" }
        if let lowerBound_mm { return "≥ "+magnitude(lowerBound_mm,places:4)+" mm" }
        return "Unavailable"
    }
    static func unknown(_ i:Int,_ j:Int,_ reason:String) -> Self {
        Self(a:i,b:j,kind:.unknown,gap_mm:nil,lowerBound_mm:nil,common_mm3:nil,method:reason)
    }
    static func measured(_ i:Int,_ j:Int,_ distance:Double,_ volume:Double,_ minGap:Double,_ method:String) -> Self {
        guard distance.isFinite && volume.isFinite && distance >= 0 && volume >= 0 && (volume == 0 || distance == 0) else {
            return .unknown(i,j,"Inconsistent measurement.")
        }
        let gap = distance < 1e-10 ? 0 : distance
        let kind:FitKind = volume > 0 ? .overlap : gap < minGap && minGap-gap > 1e-10 ? .tight : gap == 0 ? .touch : .clear
        return Self(a:i,b:j,kind:kind,gap_mm:gap,lowerBound_mm:nil,common_mm3:volume,method:method)
    }
}

private struct AnalyticBody {
    var bounds:Bounds?
    var exactBox = false
    var radius:Double?
    init(_ body:Body) {
        let p = body.part
        guard !p.requiresKernel && p.kind != .truss && p.kind != .sketch else { return }
        var box = Bounds()
        for axis in Axis.allCases {
            guard let range = try? body.interval(along:axis) else { return }
            box.low[axis.index] = range.lowerBound*1000
            box.high[axis.index] = range.upperBound*1000
        }
        bounds = box
        if p.kind == .sphere { radius = p.size.radius*1000 }
        if p.kind.rectangular && (p.kind != .beam || p.size.profile == .solid) {
            exactBox = (0..<3).allSatisfy { i in
                let v = body.frame.basis[i]
                return [abs(v.x),abs(v.y),abs(v.z)].sorted() == [0.0,0.0,1.0]
            }
        }
    }
    func compare(_ rhs:Self,_ i:Int,_ j:Int,_ limit:Double) -> FitPair? {
        guard let a = bounds, let b = rhs.bounds else { return nil }
        if let r = radius, let s = rhs.radius {
            let d = (a.center-b.center).norm
            let overlap = r+s-d
            let volume:Double
            if overlap <= 1e-10 { volume = 0 }
            else if d <= abs(r-s) { volume = 4 * .pi * pow(min(r,s),3)/3 }
            else { volume = .pi*overlap*overlap*(d*d+2*d*(r+s)-3*(r-s)*(r-s))/(12*d) }
            return .measured(i,j,max(0,-overlap),volume,limit,"Analytic spheres")
        }
        let gap = boxGap(a.low,a.high,b.low,b.high)
        if exactBox && rhs.exactBox {
            let section = BoxOverlap(a,b)
            var pair = FitPair.measured(i,j,gap,section?.volume ?? 0,limit,"Analytic boxes")
            pair.box = section
            return pair
        }
        // Disjoint enclosing intervals certify only a lower bound. Their
        // overlap never certifies a collision between the actual shapes.
        if gap > limit+1e-8 {
            return FitPair(a:i,b:j,kind:.clear,gap_mm:nil,lowerBound_mm:gap,common_mm3:0,method:"Analytic world bounds")
        }
        return nil
    }
}

struct FitAudit: Encodable, Sendable {
    struct Instance: Encodable, Sendable {
        let part:UUID
        let name:String
        let copy:Int
        let hidden:Bool
        var title:String { name+" #"+String(copy) }
    }
    let revision:String
    let options:FitOptions
    let instances:[Instance]
    let pairs:[FitPair]
    let status:String
    let scope = "Undeformed production instances including hidden copies. Zero minimum allows face contact. Positive common volume fails. Native roundoff band 1e-10 mm. OCCT uses its modeling tolerances."
    let overlaps, insufficient, touching, unsupported:Int
    init(_ project:Project,_ scene:Scene,options:FitOptions = FitOptions()) throws {
        let bodies = scene.production
        try options.validate(bodies)
        self.options = options
        revision = try project.revision
        instances = bodies.map { Instance(part:$0.part.id,name:$0.part.name,copy:$0.instance+1,hidden:$0.part.hidden) }
        let simple = bodies.map(AnalyticBody.init)
        var completed = [FitPair]()
        var pending = [[Int]]()
        for i in bodies.indices {
            try Task.checkCancellation()
            for j in (i+1)..<bodies.count where options.includes(bodies[i].part.id,bodies[j].part.id) {
                try require(completed.count + pending.count < 25000,"More than 25,000 pairs. Limit inspection to a component.")
                if let match = simple[i].compare(simple[j],i,j,options.minimum_mm) { completed.append(match) }
                else if bodies[i].part.kind == .truss || bodies[j].part.kind == .truss {
                    completed.append(.unknown(i,j,"Truss centreline rods are outside solid inspection."))
                } else if !options.kernel || !SolidKernel.available {
                    completed.append(.unknown(i,j,options.kernel ? SolidKernel.missing : "Enable the solid kernel to measure this pair."))
                } else if pending.count >= 512 {
                    completed.append(.unknown(i,j,"Kernel pair limit reached. Narrow the inspection to a component."))
                } else { pending.append([i,j]) }
            }
        }
        if !pending.isEmpty {
            do {
                let (method,results) = try SolidKernel.contacts(project,scene:scene,pairs:pending)
                for (pair,result) in zip(pending,results) {
                    let i = pair[0], j = pair[1]
                    if let d = result.distance_m, let v = result.intersection_m3, result.error == nil {
                        completed.append(.measured(i,j,d*1000,v*1e9,options.minimum_mm,method))
                    } else { completed.append(.unknown(i,j,result.error ?? "Incomplete solid measurement.")) }
                }
            } catch {
                try Task.checkCancellation()
                for x in pending { completed.append(.unknown(x[0],x[1],error.localizedDescription)) }
            }
        }
        try Task.checkCancellation()
        pairs = completed.sorted { a,b in
            if a.kind != b.kind { return a.kind.order < b.kind.order }
            if a.kind == .overlap, let x = a.common_mm3, let y = b.common_mm3, x != y { return x > y }
            let x = a.gap_mm ?? a.lowerBound_mm ?? 0, y = b.gap_mm ?? b.lowerBound_mm ?? 0
            return x == y ? a.id < b.id : x < y
        }
        overlaps = pairs.filter { $0.kind == .overlap }.count
        insufficient = pairs.filter { $0.kind == .tight }.count
        touching = pairs.filter { $0.kind == .touch }.count
        unsupported = pairs.filter { $0.kind == .unknown }.count
        status = overlaps+insufficient > 0 ? "FAIL" : (pairs.isEmpty || unsupported > 0 ? "UNSUPPORTED" : "PASS")
    }
    func csv() throws -> Data {
        var table = CSVTable(["revision","part_a","instance_a","name_a","part_b","instance_b","name_b","minimum_mm",
                              "result","gap_mm","lower_bound_mm","common_mm3","method","box_axis","box_b_to_contact_mm"])
        for p in pairs {
            let a = instances[p.a], b = instances[p.b]
            func n(_ v:Double?) -> String { v.map { String($0) } ?? "" }
            try table.row([revision,a.part.uuidString,String(a.copy),CSVTable.label(a.name),b.part.uuidString,String(b.copy),
                           CSVTable.label(b.name),String(options.minimum_mm),p.kind.rawValue,n(p.gap_mm),n(p.lowerBound_mm),
                           n(p.common_mm3),CSVTable.label(p.method),p.box?.moveAxis.rawValue ?? "",n(p.box?.moveBToContact_mm)])
        }
        return table.data
    }
    func highlighted(_ source:Scene,pair:FitPair?,isolated:Bool) -> Scene {
        var copy = source
        copy.generation = UUID()
        let collisions = Set(pairs.filter(\.fails).flatMap { [$0.a,$0.b] })
        copy.bodies = source.production.enumerated().compactMap { index,body -> Body? in
            guard !isolated || pair == nil || index == pair?.a || index == pair?.b else { return nil }
            var item = body.part
            item.hidden = false
            if let pair {
                item.finish = index == pair.a ? .coral : index == pair.b ? .cobalt : .titanium
            } else { item.finish = collisions.contains(index) ? .coral : .titanium }
            return Body(part:item,geometry:body.geometry,frame:body.frame,instance:body.instance)
        }
        return copy
    }
}
