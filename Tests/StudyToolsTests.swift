import Foundation

extension Checks {
    @MainActor mutating func parameterTests() throws {
        for (raw,mm) in [("−4",-4.0),("0mm",0),("1,5 cm",15),(".002 M",2),("1/4 in",6.35),("2″",50.8),("−1/2\"", -12.7),("3/8 cm",3.75)] {
            near(try checked(parseDimension(raw)),mm,"length " + raw)
        }
        for raw in ["1/0 in","mm","2/3/4 mm","10 Nm","1/2","2 3/4 in","4e3m","1.2.3","NaN mm","1/-2 cm","2mm mm","/4 in"] {
            check(parseDimension(raw) == nil,"reject dimension " + raw)
        }
        let original = Example.gantry.project()
        check(Example.rig.project().parts[0].id.uuidString == "45712110-C197-4AC0-8041-000000000001","original fixture ID stable")
        let store = StudioStore(initial:original)
        let beam = original.parts[0]
        let graph = original.parameters!
        var tokens = ParameterBook(variables:[DesignVariable(name:"e",expression:"3"),
                                             DesignVariable(name:"edge",expression:"e + 1"),
                                             DesignVariable(name:"result",expression:"1e-3 + edge + e")])
        rejects("rename collision") { try tokens.rename("e",to:"edge") }
        try tokens.rename("e",to:"margin")
        check(tokens.variables[2].expression == "1e-3 + edge + margin","preserve exponents and unrelated identifiers")
        near(try tokens.values()["result"] ?? 0,7.001,"evaluate renamed dependency")
        var changed = graph
        try changed.rename("span",to:"width_of_rig")
        check(changed.links.first?.expression == "width_of_rig" && changed.presets.first?.inputs["width_of_rig"] == 320,"linked rename through presets")
        try changed.restore("Long span")
        check(try original.applying(changed).parts[0].size.length == 0.44,"renamed preset")
        let usage = try graph.usage(graph.values())
        check(usage["running_gap"]?.count == 2 && usage["span"]?.count == 21,"transitive usage")
        check(try ParameterBook.decode(jsonBytes(graph)) == graph,"parameter file round trip")
        rejects("strict parameter import") { try ParameterBook.decode(Data("{\"variables\":[],\"links\":[],\"presets\":[],\"run\":1}".utf8)) }
        let first = try Verification(original,store.scene)
        check(first.results.map(\.status) == ["FAIL","PASS","PASS","PASS"],"tight guides only")
        var reversed = graph
        reversed.variables.reverse()
        check(try reversed.values()["guide"] == 19,"forward references and reverse order")
        var nested = ParameterBook()
        for i in (0..<64).reversed() {
            nested.variables.append(DesignVariable(name:"v\(i)",expression:i == 0 ? "2e-1" : "v\(i-1) + 1"))
        }
        near(try nested.values()["v63"] ?? -1,63.2,"long dependency chain")
        nested.variables.append(DesignVariable(name:"extra",expression:"3"))
        rejects("parameter budget") { try nested.values() }
        for s in ["missing + 10","half * 2","span","1/0","1e317","abs(8)","import os","2**3","1\\nprint(2)","0","-2"] {
            var edited = graph
            edited.variables[0].expression = s
            rejects("invalid formula "+s) { try original.applying(edited) }
        }
        var edited = graph
        edited.variables.append(edited.variables[0])
        rejects("duplicate variable") { try original.applying(edited) }
        edited = graph
        edited.links.append(edited.links[0])
        rejects("duplicate link") { try original.applying(edited) }
        edited = graph
        edited.links[0].field = .radius
        rejects("unused size field") { try original.applying(edited) }
        edited = graph
        edited.links[0].part = UUID()
        rejects("dangling link") { try original.applying(edited) }
        edited = graph
        try edited.restore("Workshop")
        let fixed = try original.applying(edited)
        check(try Verification(fixed,Scene.evaluate(fixed)).status == "PASS","compatible configuration")
        let expected = try fixed.revision
        check(try ProjectFile.decode(ProjectFile.data(fixed)).revision == expected,"stable round trip")
        var locked = original
        locked.parts[15].locked = true
        rejects("link edits locked target") { try locked.applying(edited) }
        check(store.transact("Adjust guide") { $0.project = try $0.project.applying(edited) },"apply linked edit")
        near(store.project.parts[15].pose.origin.z,0.0215,"first linked guide")
        near(store.project.parts[16].pose.origin.z,-0.0215,"second linked guide")
        store.undo()
        check(store.project == original,"linked transaction undo")
        store.redo()
        check(store.project == fixed,"linked transaction redo")
        check(!store.editPart("Direct edit",id:beam.id) { $0.size.length = 0.6 } && store.project == fixed,"cannot silently replace driven value")
        try edited.restore("Long span")
        let wide = try original.applying(edited)
        near(wide.parts[0].size.length,0.44,"linked length")
        near(wide.parts[1].pose.origin.x,-0.22,"left moves with length")
        near(wide.parts[7].pose.origin.x,0.22,"right moves with length")
        let large = try Verification(wide,Scene.evaluate(wide))
        check(large.results[1].status == "FAIL" && large.results[2].status == "FAIL","extended configuration fails travel and envelope")
        try edited.capture("Custom")
        rejects("duplicate configuration") { try edited.capture("Custom") }
        edited.variables[0].expression = "160 * 2"
        rejects("configuration cannot override dependent formula") { try edited.restore("Custom") }
        var modified = wide
        modified.parts[0].size.length = 0.243
        rejects("tampered dimensions") { try ProjectFile.decode(jsonBytes(modified)) }
        check(try fixed.revision != original.revision,"parameter revision")
    }

    mutating func envelopeTests() throws {
        var p = Part.make(.beam)
        p.size = Dimensions(length:0.24,width:0.03,height:0.02)
        p.load = BeamCase(force:10)
        p.scenarios = [
            NamedLoad(name:"Reverse",load:BeamCase(force:-5)),
            NamedLoad(name:"Peak",load:BeamCase(force:20),factor:0.75)
        ]
        let family = try LoadEnvelope(p)
        // Independent rectangular PL³ / 3EI and M y / I in N and mm.
        let I = 30.0*pow(20.0,3.0)/12
        for (row,P) in zip(family.rows,[10.0,-5,15]) {
            near(row.solution.tip*1000,P*pow(240.0,3.0)/(3*3000*I),"signed tip")
            near(row.solution.at(0).stress/1e6,P*240*10/I,"signed top stress")
        }
        near(family.peak(.displacement).value,1.152,"analytical travel envelope")
        near(family.peak(.stress).value,1.8,"analytical stress envelope")
        check(family.peak(.moment).name == "Peak","moment governing case")
        near(family.sample(0.24).min_mm,-0.384,"negative range")
        near(family.sample(0.24).max_mm,1.152,"positive range")
        check(family.positions == Array(Set(family.positions)).sorted(),"ordered unique sample stations")
        let csv = String(decoding:try family.csv("revision"),as:UTF8.self)
        check(csv.contains("0.75,15.0,1.0"),"export effective load")
        var q = p
        try q.promoteCase("Peak")
        near(q.load?.force ?? 0,15,"promote factored case")
        check(q.scenarios.contains { $0.load.force == 10 },"previous primary preserved")
        q = p
        q.scenarios[0].load = BeamCase(support:.simple,force:100,fraction:0.379,distributed:65,couple:0.02)
        let sample = try LoadEnvelope(q)
        for r in sample.rows {
            check(sample.positions.contains(r.solution.bendLocation) && sample.positions.contains(r.solution.a),"sample exact extrema and discontinuities")
        }
        var rule = Requirement(id:"All scenarios",part:p.id,metric:.caseTravel,expected:1.1)
        func result(_ item:Part) throws -> CheckResult { try CheckResult(rule,Scene.evaluate(Project(version:3,title:"Study",parts:[item]))) }
        check(try result(p).status == "FAIL","test all loads")
        rule.metric = .caseStress
        rule.expected = 2
        check(try result(p).status == "PASS" && result(p).unit == "MPa","stress case requirement")
        q.scenarios[0].load = BeamCase(force:100000)
        check(try result(q).status == "UNSUPPORTED","warning in one case prevents pass")
        q.scenarios = []
        check(try result(q).status == "UNSUPPORTED","no named scenarios")
        for n in [0.0,-1.0,101.0,Double.infinity] {
            var invalid = p
            invalid.scenarios[0].factor = n
            rejects("invalid load factor") { try invalid.validate() }
        }
        q = p
        q.scenarios[1].name = "Reverse"
        rejects("duplicate load name") { try q.validate() }
        q.scenarios[1].name = "Primary"
        rejects("primary name reserved") { try q.validate() }
        q = p
        q.scenarios[0].load.force = 900000
        q.scenarios[0].factor = 2
        rejects("factored load exceeds domain") { try q.validate() }
        rejects("cannot solve a block") { try LoadEnvelope(Part.make(.block)) }
    }
}
