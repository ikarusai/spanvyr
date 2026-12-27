import Foundation

extension Checks {
    @MainActor mutating func lessonTests() throws {
        var exercise = BeamLesson()
        let initial = try exercise.solve().base
        near(initial.section.inertia*1e12,4320,"12 mm section inertia")
        near(initial.mass*1e3,107.136,"reference mass")
        near(initial.tip*1e3,16.0/9,"reference tip")
        near(initial.peakStress/1e6,5.0/3,"reference peak")
        exercise.choose(.quarter)
        let adjusted = try exercise.solve().adjusted
        near(adjusted.tip*1e3,2.0/9,"double-depth tip")
        near(adjusted.mass*1e3,214.272,"double-depth mass")
        near(adjusted.peakStress/1e6,5.0/12,"double-depth peak")
        check(exercise.prediction == .quarter,"prediction is a learner choice independent of equations")
        for h in 12...24 {
            exercise.depth = h
            exercise.force = 8
            let pair = try exercise.solve()
            let ratio = Double(h)/12
            near(pair.adjusted.tip/pair.base.tip,1/(ratio*ratio*ratio),"interactive cube law")
            near(pair.adjusted.mass/pair.base.mass,ratio,"mass law")
            check(pair.adjusted.warnings.isEmpty,"within teaching assumptions")
        }
        let p = try exercise.project()
        check(p.variants.count==2 && p.readings.isEmpty,"exercise into comparison")
        for mode in [Workspace.simulation,.optimize,.experiment] {
            let app = StudioStore()
            try app.beginExercise(p,in:mode)
            check(app.workspace == mode && app.beam?.input == p.variants[1].input,"native lesson route "+mode.rawValue)
            if mode == .optimize { check(app.exploration == .compare,"comparison linked") }
            check(app.study.problem == nil && !app.isDirty && app.fileURL == nil,"editable detached exercise")
        }
        exercise.depth = 0
        rejects("invalid lesson") { try exercise.project() }
    }
}
