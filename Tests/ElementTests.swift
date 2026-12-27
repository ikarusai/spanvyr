import Foundation

extension Checks {
    mutating func elementTests() throws {
        let k = [[4.0,-1.0],[-1.0,3.0]]
        let y = try SPD.solve(k,[6,4],fixed:[])
        near(y[0],2,"dense x")
        near(y[1],2,"dense y")
        let fixed = try SPD.solve(k,[6,4],fixed:[0])
        near(fixed[0],0,"constrained x")
        near(fixed[1],4/3,"constrained y")
        rejects("zero-load mechanism") { try SPD.solve([[1,-1],[-1,1]],[0,0],fixed:[]) }
        rejects("nonfinite stiffness") { try SPD.solve([[1,.nan],[.nan,1]],[1,2],fixed:[]) }
        rejects("nonsymmetric") { try SPD.solve([[4,2],[1,2]],[1,1],fixed:[]) }
        rejects("bad restraint") { try SPD.solve(k,[1,1],fixed:[5]) }
        rejects("negative stiffness") { try SPD.solve([[1,4],[4,1]],[1,1],fixed:[]) }

        var input = try BeamInput(Part.make(.beam))
        let one = try BeamElements(input,count:1)
        near(one.at(0.24).displacement,0.0015,"one element tip")
        near(one.at(0).stress,1_875_000,"one element bending stress")
        near(one.at(0.07).shear,10,"one element shear")
        near(one.at(0).strain,625e-6,"one element strain")
        near(one.reactions[0],10,"one element reaction")
        near(one.reactions[1],2.4,"one element reaction moment")
        rejects("empty mesh") { try BeamElements(input,count:0) }
        rejects("oversized mesh") { try BeamElements(input,count:1000000) }
        // The 11th interior node on this mesh maps back to 10.999999999999998.
        // An exact nodal load produces a piecewise cubic, with a shear jump of P.
        for support in Supports.allCases {
            input.load = BeamCase(support:support, force:16, fraction:11.0/16)
            let fe = try BeamElements(input,count:16)
            let x = input.load.fraction*input.size.length
            let expectedLeft = support == .cantilever ? 16.0 : 5.0
            near(fe.at(x,fromLeft:true).shear,expectedLeft,"FE shear before loaded node",absTol:1e-7)
            near(fe.at(x).shear,expectedLeft-16,"FE shear after loaded node",absTol:1e-7)
            near(fe.at(x-fe.h*1e-9).shear,expectedLeft,"FE interior before node",absTol:1e-7)
            near(fe.at(x+fe.h*1e-9,fromLeft:true).shear,expectedLeft-16,"FE interior after node",absTol:1e-7)
        }
        for support in Supports.allCases {
            for load in [
                BeamCase(support:support,force:10,fraction:0.5),
                BeamCase(support:support,force:0,distributed:180),
                BeamCase(support:support,force:0,couple:-0.8),
                BeamCase(support:support,force:-15,fraction:0.37,distributed:250,couple:0.125),
                BeamCase(support:support,force:0)
            ] {
                input.load = load
                let exact = try BeamSolution(input)
                for n in [2,4,8,16,32,64] {
                    let fe = try BeamElements(input,count:n)
                    near(fe.reactions[0],exact.leftReaction,"FE reaction",absTol:2e-7,relTol:1e-7)
                    near(fe.reactions[support == .simple ? n*2 : 1],support == .simple ? exact.rightReaction : exact.rootMoment,
                         "FE end constraint",absTol:2e-7,relTol:1e-7)
                    near(fe.dofs[0],0,"w=0")
                    near(fe.dofs[support == .simple ? n*2 : 1],0,"second BC")
                    for i in 0...n {
                        let x = Double(i)*fe.h
                        let actual = fe.at(x), ref = exact.at(x)
                        near(actual.displacement,ref.displacement,"nodal FE displacement",absTol:5e-11,relTol:5e-8)
                        if load.distributed == 0 {
                            near(actual.stress,ref.stress,"FE stress at aligned point-force mesh",absTol:0.025,relTol:2e-7)
                        }
                    }
                }
            }
            input.load = BeamCase(support:support,force:0,distributed:180)
            let exact = try BeamSolution(input)
            let trend = try ConvergenceRow.study(exact)
            // On a uniform beam the cubic nodal interpolant differs by
            // q s² (h−s)² / (24 EI) on each element. Its midpoint error and the
            // curvature error at either end give independent absolute benchmarks.
            let inertia = 0.03 * pow(0.016,3) / 12
            for row in trend {
                let h = 0.24 / Double(row.count)
                let d = 180 * pow(h,4) / (384 * 3e9 * inertia)
                let s = 180 * h * h * 0.008 / (12 * inertia)
                near(row.displacementError,d,"uniform-load FE interpolation error",absTol:1e-12,relTol:0.001)
                near(row.stressError,s,"uniform-load FE surface stress error",absTol:0.01,relTol:1e-6)
            }
            for i in 1..<trend.count {
                let a = trend[i-1], b = trend[i]
                check(a.displacementError > 14*b.displacementError,"quartic displacement convergence \(b.count)")
                check(a.stressError > 3.9*b.stressError,"quadratic stress convergence \(b.count)")
            }
            print("UDL · \(support.rawValue) · n=2…32 · peak sample error mm",trend.map { String(format:"%.4e",$0.displacementError*1e3) },
                  " · Pa",trend.map { String(format:"%.4e",$0.stressError) })
            input.load = BeamCase(support:support,force:10,fraction:0.37,distributed:50,couple:-0.2)
            let mixed = try ConvergenceRow.study(BeamSolution(input))
            check(mixed.last!.stressError < mixed.first!.stressError*0.15, "mixed nonaligned stress converges")
            check(mixed.last!.displacementError < mixed.first!.displacementError*0.005, "mixed nonaligned displacement converges")
        }
    }
}
