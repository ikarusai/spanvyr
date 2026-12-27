import Foundation

/// Two-node Euler–Bernoulli elements, cubic Hermite basis [w0, θ0, w1, θ1].
/// Positive transverse DOFs are downward. Rotations are dw/dx, positive clockwise.
struct BeamElements: Sendable {
    let input: BeamInput
    let count: Int
    let h, ei: Double
    let dofs: [Double]
    let reactions: [Double]

    static func shape(_ r: Double, _ h: Double) -> [Double] {
        let s = 1-r
        return [s*s*(1+2*r),h*r*s*s,r*r*(1+2*s),-h*r*r*s]
    }

    init(_ input: BeamInput, count n: Int) throws {
        try input.validate()
        try require((1...64).contains(n), "Use 1–64 beam elements.")
        self.input = input
        self.count = n
        let h = input.size.length/Double(n), h2 = h*h
        self.h = h
        let ei = input.material.modulus*input.size.section.inertia
        self.ei = ei
        let dimension = 2*(n+1)
        let block = [[12.0,6*h,-12,6*h], [6*h,4*h2,-6*h,2*h2],
                     [-12.0,-6*h,12,-6*h], [6*h,2*h2,-6*h,4*h2]]
        let q = input.load.distributed
        let uniform = [q*h/2,q*h2/12,q*h/2,-q*h2/12]
        var k = Array(repeating:Array(repeating:0.0,count:dimension),count:dimension)
        var f = Array(repeating:0.0,count:dimension)
        for e in 0..<n {
            for i in 0..<4 {
                let row = 2*e+i
                f[row] += uniform[i]
                for j in 0..<4 { k[row][2*e+j] += block[i][j]*ei/(h*h2) }
            }
        }
        let location = input.load.fraction*Double(n)
        let element = min(n-1,Int(location))
        let shape = Self.shape(location-Double(element),h)
        for i in 0..<4 { f[2*element+i] += input.load.force*shape[i] }
        f[2*n+1] += input.load.couple
        let restrained: Set<Int> = input.load.support == .cantilever ? [0,1] : [0,2*n]
        let answer = try SPD.solve(k,f,fixed:restrained)
        self.dofs = answer
        var reactions = Array(repeating:0.0,count:dimension)
        for i in restrained {
            // Positive reaction here means upward force or counterclockwise couple.
            reactions[i] = f[i]
            for j in answer.indices { reactions[i] -= k[i][j]*answer[j] }
        }
        try require(reactions.allSatisfy(\.isFinite),"Invalid finite-element reaction.")
        self.reactions = reactions
    }

    func at(_ x: Double, fromLeft: Bool = false) -> BeamStation {
        let p = x.clamped(0,input.size.length)
        // Even an exact node position in metres can divide to just below its index.
        // Resolve both traces at a node before choosing an element. A nearby point
        // inside an element must still use that element, regardless of side request.
        let raw = p/h
        let node = raw.rounded()
        let atNode = abs(raw - node) <= 4*max(raw.ulp,node.ulp)
        let coordinate = p == input.size.length ? Double(count) : (atNode ? node : raw)
        let offset = atNode && fromLeft ? 1 : 0
        let e = (Int(coordinate)-offset).clamped(0,count-1)
        let t = (coordinate - Double(e)).clamped(0,1)
        let d = Array(dofs[(2*e)..<(2*e+4)])
        let shape = Self.shape(t,h)
        let n1 = [-6*t*(1-t)/h,(1-t)*(1-3*t),6*t*(1-t)/h,t*(3*t-2)]
        let n2 = [(-6+12*t)/(h*h),(-4+6*t)/h,(6-12*t)/(h*h),(-2+6*t)/h]
        let n3 = [12/(h*h*h),6/(h*h),-12/(h*h*h),6/(h*h)]
        func dot(_ a: [Double]) -> Double { a.indices.reduce(0) { $0 + a[$1]*d[$1] } }
        let curvature = dot(n2)
        let strain = curvature * input.size.height / 2
        return BeamStation(x:p,displacement:dot(shape),slope:dot(n1),moment:ei*curvature,shear:-ei*dot(n3),
                           stress:strain * input.material.modulus,strain:strain)
    }
}

struct ConvergenceRow: Equatable, Identifiable, Sendable {
    let count: Int
    let displacementError: Double
    let stressError: Double
    var id: Int { count }

    static func study(_ exact: BeamSolution, counts: [Int] = [2,4,8,16,32]) throws -> [Self] {
        try counts.map { n in
            let fe = try BeamElements(exact.input,count:n)
            var displacement = 0.0, stress = 0.0
            func compare(_ x: Double, _ fromLeft: Bool) {
                let a = exact.at(x), b = fe.at(x,fromLeft:fromLeft)
                displacement = max(displacement,abs(a.displacement-b.displacement))
                stress = max(stress,abs(a.stress-b.stress))
            }
            for j in 0..<(8*n+1) {
                let x = exact.span*Double(j)/Double(8*n)
                compare(x,false)
                if j%8==0 { compare(x,true) }
            }
            compare(exact.a,false)
            compare(exact.bendLocation,false)
            return Self(count:n,displacementError:displacement,stressError:stress)
        }
    }
}
