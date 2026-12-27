import Foundation

extension Checks {
    @MainActor mutating func searchTests() async throws {
        for game in Challenge.allCases {
            let result = try Sweep(game.input,game.spec)
            let expected = game == .light ? 232 : 79
            let total = game == .light ? 2925 : 1755
            check(result.candidates.count == total,"grid cardinality")
            check(result.feasibleCount == expected,"independent challenge survivors \(result.feasibleCount)")
            let winner = try checked(result.best)
            near(winner.mass*1000,game == .light ? 43.3008 : 41.9616,"best mass")
            near(winner.beam.input.size.width,game == .light ? 0.038 : 0.040,"best width")
            near(winner.beam.input.size.height,game == .light ? 0.024 : 0.018,"best height")
            near(winner.beam.input.size.wall,game == .light ? 0.0015 : 0.002,"best thickness")
            check(winner.beam.input.size.profile == .iBeam,"winner section")
            near(game.score(winner.beam,sweep:result),100,"winning score")
            check(game.score(try BeamSolution(game.input),sweep:result) == 0,"overweight entry")
            var spoof = winner.beam.input
            spoof.load.force = 0
            check(!game.eligible(spoof),"cannot alter load")
            let invalid = Variant(name:"Mislabelled",input:spoof,challenge:game)
            rejects("tampered challenge") { try invalid.validate() }

            let feasible = result.candidates.filter(\.feasible)
            var front = Set<Int>()
            for a in feasible {
                let dominated = feasible.contains { b in
                    let otherMass = (b.mass*1e12).rounded(), mass = (a.mass*1e12).rounded()
                    return otherMass <= mass && b.deflection <= a.deflection &&
                        (otherMass < mass || b.deflection < a.deflection || b.id < a.id)
                }
                if !dominated { front.insert(a.id) }
            }
            check(front==Set(result.frontier),"pairwise Pareto check")
            check(result.frontier == (try Sweep(game.input,game.spec)).frontier,"same grid same frontier")
            for (a,b) in zip(result.frontier,result.frontier.dropFirst()) {
                check(result.candidates[a].mass < result.candidates[b].mass,"Pareto increasing mass")
                check(result.candidates[a].deflection > result.candidates[b].deflection,"Pareto decreasing deflection")
            }
            let data = Sensitivity.table(try BeamSolution(game.input))
            near(try checked(data.first { $0.parameter=="Height" }).displacement,-3,"depth sensitivity")
            near(try checked(data.first { $0.parameter=="Width" }).displacement,-1,"width sensitivity")
            near(try checked(data.first { $0.parameter=="Span" }).displacement,3,"length sensitivity")
            near(try checked(data.first { $0.parameter=="Modulus" }).displacement,-1,"modulus sensitivity")
            near(try checked(data.first { $0.parameter=="Density" }).mass,1,"density sensitivity")
            let w = winner.beam
            near(try checked(w.strengthPerWeight),w.input.material.limit/w.peakStress*w.load.force/(9.80665*w.mass),"strength per weight")
            near(try checked(w.stiffnessPerWeight),w.tipStiffness/(9.80665*w.mass),"stiffness per weight")
        }
        var bad = SearchSpec()
        bad.width.step = 0
        rejects("zero step") { try bad.validate() }
        bad.width.step = 1e-6
        rejects("oversized grid") { try bad.validate() }
        bad.width.min = Double.nan
        rejects("nonfinite range") { try bad.validate() }
        bad = SearchSpec()
        bad.profile = .box
        bad.wall = SweepAxis(min:0.025,max:0.025,step:0.001)
        rejects("no valid boxes") { try Sweep(Challenge.light.input,bad) }
        bad = SearchSpec()
        bad.maxMass = 0.001
        check(try Sweep(Challenge.light.input,bad).best == nil,"no feasible design")
        var unloaded = Challenge.light.input
        unloaded.load.force = 0
        rejects("zero-load search") { try Sweep(unloaded,SearchSpec()) }
        let store = StudioStore()
        store.workspace = .optimize
        let first = store.searchKey
        await store.runSearch(first)
        let selected = try checked(store.candidate)
        let sweep = try checked(store.currentSweep)
        let ids = sweep.candidates.filter(\.feasible).map(\.id)
        check(store.plottedIDs == ids && !ids.isEmpty && ids.count < sweep.candidates.count,"feasible-only navigation")
        store.choosePlotted(1)
        check(store.candidate?.id == ids.first,"first visible candidate")
        store.choosePlotted(Double(ids.count))
        check(store.candidate?.id == ids.last,"last visible candidate")
        for position in [0.0,1.5,Double(ids.count+1),.nan,.infinity,Double.greatestFiniteMagnitude] {
            store.choosePlotted(position)
            check(store.error != nil && store.candidate?.id == ids.last,"reject invalid navigation")
            store.error = nil
        }
        store.focusFeasible = false
        let infeasible = try checked(sweep.candidates.first(where:{ !$0.feasible }))
        store.choosePlotted(Double(infeasible.id+1))
        check(store.candidate == infeasible && store.plottedIDs.count == sweep.candidates.count,"inspect infeasible point")
        store.focusFeasible = true
        check(store.candidate == selected,"restore feasible selection on filter")
        store.frontierStep(1)
        check(store.candidate?.id == sweep.frontier[1],"next Pareto option")
        store.frontierStep(-1)
        check(store.candidate == selected && !store.isDirty,"navigation leaves project clean")
        let v = selected.beam.input
        store.saveVariant(v)
        check(store.project.variants.count == 1,"save search snapshot")
        store.applyVariant(v)
        check(store.beam?.input == v,"install variant")
        check(store.currentSweep == nil,"old sweep invalidated")
        store.configureSearch { $0.maxMass = 0.09 }
        await store.runSearch(first)
        check(store.currentSweep == nil,"late stale run discarded")
        store.undo()
        store.undo()
        check(store.project.variants.first?.input == v,"variant remains independent of edited part")
        check(try ProjectFile.decode(ProjectFile.data(store.project)) == store.project,"variant persistence")
    }
}
