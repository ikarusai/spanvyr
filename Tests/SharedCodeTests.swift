import Foundation

extension Checks {
    @MainActor mutating func sharedCodeTests() throws {
        let base = Example.gantry.project()
        let book = try checked(base.parameters)
        let source = try SharedCode.source(book)
        check(source.contains("p_half = p_span / 2") && source.contains("p_guide = p_rail_width / 2 + 3 + p_running_gap"),"all references are prefixed")
        check(try SharedCode.applying(source,to:book) == book,"generated project assignments preserve the original")
        let edit = "# new centre position\n"+source.replacingOccurrences(of:"p_span = 320",with:"p_span  =  3.4e2  # mm")
        let changed = try SharedCode.applying(edit,to:book)
        let project = try base.applying(changed)
        check(project.parts[0].size.length == 0.34 && project.parts[1].pose.origin.x == -0.17,"shared edit rebuilds crossbeam and stand")
        near(project.parts[13].size.length,0.418,"base moves with code")
        check(changed.program == edit && changed.links == book.links && changed.presets == book.presets,"preserve comments, links and configurations")
        let loaded = try ProjectFile.decode(ProjectFile.data(project))
        check(try SharedCode.source(checked(loaded.parameters)) == edit && loaded == project,"round trip annotated code")
        var revised = changed
        revised.variables[0].expression = "330"
        check(try SharedCode.source(revised) == edit.replacingOccurrences(of:"3.4e2",with:"330"),"changing one input preserves comments and formatting")
        try revised.restore("Long span")
        check(try SharedCode.source(revised).contains("p_span  =  440.0  # mm"),"applying a preset rewrites the input but keeps comments")
        try revised.rename("span",to:"height")
        check(try revised.program == nil && SharedCode.source(revised).contains("p_half = p_height / 2"),"renaming regenerates all assignment tokens")
        var forged = project
        forged.parameters?.program = source
        rejects("stale shared assignment metadata") { try forged.validate() }
        var protected = base
        protected.parts[1].locked = true
        rejects("cross-part program cannot edit locked component") { try protected.applying(changed) }
        rejects("invalid linked sizes") { try base.applying(SharedCode.applying(source.replacingOccurrences(of:"320",with:"-4"),to:book)) }
        rejects("empty book") { try SharedCode.source(ParameterBook()) }
        for extra in ["p_missing = 1","p_span = 420","p_guide = p_span","p_span = 1 / 0","import os","print(42)","#\0","x = 5","  p_span = 320",String(repeating:"#",count:SharedCode.byteLimit)] {
            rejects("extra program input \(extra.prefix(20))") { try SharedCode.applying(source+extra,to:book) }
        }
        for bad in ["p_span / 2","p_guide","part.height_mm","0 / 0","(1, 2)","3**2","1e99","pow(2,3)","-","2; x = 3"] {
            rejects("invalid assignment \(bad)") { try SharedCode.applying(source.replacingOccurrences(of:"320",with:bad),to:book) }
        }
        rejects("missing program line") { try SharedCode.applying("p_span = 340",to:book) }
        let symbols = ParameterBook(variables:[DesignVariable(name:"class",expression:"e + 1e-2 * e1"),
                                              DesignVariable(name:"e",expression:"2"),
                                              DesignVariable(name:"e1",expression:"4")])
        let ordered = try SharedCode.source(symbols)
        check(ordered == "p_e = 2\np_e1 = 4\np_class = p_e + 1e-2 * p_e1\n","valid identifiers and unchanged exponent")
        check(try SharedCode.applying(ordered,to:symbols) == symbols,"dependency order does not change UI order")
        var windows = try SharedCode.applying(ordered.replacingOccurrences(of:"\n",with:"\r\n"),to:symbols)
        windows.variables[1].expression = "3"
        check(try SharedCode.source(windows).hasPrefix("p_e = 3\r\n"),"preserve CRLF between assignments")
        check(DesignVariable(name:"alias",expression:"inf").literal == nil,"an identifier is not a nonfinite preset")
        var upper = ParameterBook(variables:[DesignVariable(name:"x",expression:"1")])
        upper.variables.append(DesignVariable(name:"many",expression:Array(repeating:"x",count:256).joined(separator:"+")))
        let wide = try SharedCode.source(upper)
        let roundTrip = try SharedCode.applying(wide,to:upper)
        check(wide.utf8.count>1000 && roundTrip == upper,"256 reference prefixes round trip")
    }
}
