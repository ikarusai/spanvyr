import Foundation

/// Small dense systems. Eliminate prescribed zero displacements, scale the free diagonal to one,
/// then use Cholesky with a pivot floor and a backward-error check. Never regularize a mechanism.
enum SPD {
    static func solve(_ k: [[Double]], _ f: [Double], fixed: Set<Int>) throws -> [Double] {
        let n = f.count
        try require((1...256).contains(n) && k.count == n && k.allSatisfy { $0.count == n } && fixed.allSatisfy(f.indices.contains),
                    "Invalid or oversized stiffness system.")
        try require(f.allSatisfy(\.isFinite) && k.allSatisfy { $0.allSatisfy(\.isFinite) }, "Non-finite matrix or load.")
        let free = f.indices.filter { !fixed.contains($0) }, m = free.count
        try require(m > 0,"All degrees of freedom are restrained. Leave at least one free direction.")
        let unstable = "The structure is unstable or poorly conditioned. Check supports, disconnected nodes and member geometry."
        let scale = try free.map { i -> Double in
            try require(k[i][i] > 0,unstable)
            return 1/sqrt(k[i][i])
        }
        var lower = Array(repeating:0.0,count:m*m)
        var value = Array(repeating:0.0,count:m)
        for i in 0..<m {
            let row = free[i]
            value[i] = f[row]*scale[i]
            for j in 0...i {
                let col = free[j]
                var entry = k[row][col]*scale[i]*scale[j]
                try require(abs(entry - k[col][row]*scale[j]*scale[i]) <= 1e-9, "Stiffness matrix is not symmetric.")
                for p in 0..<j { entry -= lower[i*m+p]*lower[j*m+p] }
                if i == j {
                    try require(entry.isFinite && entry > 1e-12,unstable)
                    lower[i*m+j] = sqrt(entry)
                } else {
                    lower[i*m+j] = entry / lower[j*m+j]
                    value[i] -= lower[i*m+j]*value[j]
                }
            }
            value[i] /= lower[i*m+i]
        }
        var answer = Array(repeating:0.0,count:n)
        for i in (0..<m).reversed() {
            for j in (i+1)..<m { value[i] -= lower[j*m+i]*value[j] }
            value[i] /= lower[i*m+i]
            answer[free[i]] = value[i]*scale[i]
        }
        try require(answer.allSatisfy(\.isFinite),unstable)
        for row in free {
            var residual = -f[row], bound = abs(f[row])
            for j in free {
                let term = k[row][j]*answer[j]
                residual += term
                bound += abs(term)
            }
            try require(abs(residual) <= 2e-9*max(bound,1e-15), "Linear equilibrium residual is too large. Check the scale of the model.")
        }
        return answer
    }
}
