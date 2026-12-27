import Foundation
import simd

/// Cyclic basis keeps local +Z on the chosen normal, with a right-handed frame.
func constructionFrame(_ reference:Frame,normal:Axis,offset:Double) -> Frame {
    let i = normal.index
    let basis = M3(columns:(reference.basis[(i+1)%3],reference.basis[(i+2)%3],reference.basis[i]))
    return Frame(basis:basis,origin:reference.origin+reference.basis[i]*offset)
}

func axisAngle(_ first:Frame,_ second:Frame,axis:Axis) -> Double {
    acos(simd_dot(first.basis[axis.index],second.basis[axis.index]).clamped(-1,1))*180 / .pi
}

extension Body {
    /// Extrema of the actual primitive along a world axis. The convex hull of
    /// each straight rectangular, I or hollow box beam has all eight corners.
    func interval(along axis:Axis) throws -> ClosedRange<Double> {
        try require(!part.requiresKernel && part.kind != .sketch && part.kind != .truss,
                    "The assembly contains a non-primitive source. No mesh envelope substituted.")
        let v = frame.basis.transpose * axis.unit
        let center = frame.origin[axis.index], size = part.size
        let half = v.y * size.height / 2
        let radial = hypot(v.x,v.z) * size.radius
        let radius: Double
        switch part.kind {
        case .sphere: radius = size.radius
        case .tube,.cylinder: radius = abs(half)+radial
        case .cone:
            return (center + min(half,-half-radial))...(center + max(half,-half+radial))
        case .block,.plate,.beam:
            radius = (abs(v.x)*size.length+abs(v.y)*size.height+abs(v.z)*size.width)/2
        default: throw StudioError("Unsupported envelope.")
        }
        return (center-radius)...(center+radius)
    }
}

extension Scene {
    func assemblySpan(_ axis:Axis) throws -> Double {
        let ranges = try production.map { try $0.interval(along:axis) }
        guard let lo = ranges.map(\.lowerBound).min(), let hi = ranges.map(\.upperBound).max() else {
            throw StudioError("The assembly has no production bodies.")
        }
        return hi-lo
    }
}
