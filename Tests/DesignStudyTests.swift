import Foundation

extension Checks {
    mutating func designStudyTests() throws {
        let gantry = Example.gantry.project()
        let scene = try Scene.evaluate(gantry)
        check(try DesignPlan.grid(-1,1,3) == [-1,0,1],"endpoints and midpoint")
        check(try DesignPlan.grid(1,1.nextUp,2) == [1,1.nextUp],"distinct adjacent endpoints")
        rejects("insufficient floating point range") { try DesignPlan.grid(1,1.nextUp,3) }
        for (lo,hi,n) in [(1.0,1.0,3),(3,1,3),(-1,1,1),(0,1,42),(0,Double.infinity,3),(Double.nan,1,3)] {
            rejects("invalid scan bounds") { try DesignPlan.grid(lo,hi,n) }
        }
        let saved = try DesignStudy(gantry,scene,plan:DesignPlan())
        check(saved.points.map(\.status) == ["FAIL","PASS","FAIL"] && saved.bestIndex == 1,"only Workshop qualifies")
        check(saved.points[0].inspection?.overlaps == 2 && saved.points[1].inspection?.overlaps == 0,"each design audited")
        check(saved.points[2].passed == 1 && saved.points[1].passed == 4,"re-evaluate every rule")
        let workshop = try saved.applying(1,to:gantry)
        check(workshop.parameters?.variables[2].literal == 1.5 && gantry.parameters?.variables[2].literal == -1,"immutable source")
        rejects("stale apply") { try saved.applying(1,to:workshop) }
        rejects("invalid apply") { try saved.applying(99,to:gantry) }
        rejects("failing apply") { try saved.applying(2,to:gantry) }
        check(try jsonBytes(saved) == jsonBytes(DesignStudy(gantry,scene,plan:DesignPlan())),"deterministic matrix")
        check(try String(decoding:saved.csv(),as:UTF8.self).split(whereSeparator:\.isNewline).count == 4,"one line per configuration")
        let live = try Scene.evaluate(workshop)
        var plan = DesignPlan(parameter:"span",lower:300,upper:340,samples:5)
        let sweep = try DesignStudy(workshop,live,plan:plan)
        check(sweep.points.map(\.status) == ["PASS","PASS","PASS","FAIL","FAIL"],"travel gates range")
        check(sweep.best?.input.value == 300 && sweep.passing == 3,"choose lightest passing design")
        near(try checked(sweep.points[2].mass_g),live.mass*1000,"middle sample matches nominal")
        for row in sweep.points {
            let x = try checked(row.input.value)
            near(try checked(row.checks[2].actual),50*pow(x,3)/(48*3000*(34*pow(20,3)/12)),"independent travel for each span",relTol:1e-11)
        }
        plan.parameter = "running_gap"
        plan.lower = -1
        plan.upper = 3
        let gap = try DesignStudy(gantry,scene,plan:plan)
        check(gap.bestIndex == 2 && gap.points[2].values?["running_gap"] == 1,"first lightest tie")
        plan.minimum_mm = 0.01
        check(try DesignStudy(gantry,scene,plan:plan).passing == 0,"intentionally contacting assembly fails positive global minimum")
        plan.minimum_mm = nil
        plan.parameter = "span"
        plan.lower = -10
        plan.upper = 310
        let mixed = try DesignStudy(workshop,live,plan:plan)
        check(mixed.points[0].issue != nil && mixed.points[0].status == "UNSUPPORTED","invalid geometry retained in study")
        check(mixed.points[4].status == "PASS" && mixed.points[4].inspection == nil,"invalid sample does not abort valid later sample")
        plan.parameter = "guide"
        rejects("do not overwrite derived formulas") { try DesignStudy(gantry,scene,plan:plan) }
        var empty = gantry
        empty.requirements = nil
        let noRules = try DesignStudy(empty,Scene.evaluate(empty),plan:DesignPlan())
        check(noRules.best == nil && noRules.points[1].status == "UNSUPPORTED","fit alone cannot qualify a study")
        var stale = gantry
        stale.parameters?.variables.append(DesignVariable(name:"width2",expression:"2"))
        let badPresets = try DesignStudy(stale,Scene.evaluate(stale),plan:DesignPlan())
        check(badPresets.best == nil && badPresets.points.allSatisfy { $0.issue != nil },"presets do not change formulas")
    }
}
