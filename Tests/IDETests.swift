import Foundation

extension Checks {
    @MainActor mutating func ideTests() throws {
        let fixture = Example.fixture.project()
        let store = StudioStore(initial:fixture)
        let before = try Verification(fixture,store.scene)
        check(before.status == "FAIL" && before.results.count == 5,"Example red")
        let original = fixture.parts[0]
        let source = ParameterCode.source(original)
        func edit(_ value:String) throws -> Part {
            try ParameterCode.applying(source.replacingOccurrences(of:"wall_mm = 1",with:"wall_mm = "+value),to:original)
        }
        for expression in ["0","0/0","-1","19","3 * (4 + 2) / 0","1e309","import os","open('test')","part.wall_mm","1; 2","2**2","2 3","(1.5","1_0","3/","1 # hi\npass",String(repeating:"-",count:100)+"1"] {
            rejects("untrusted or invalid expression "+expression) { try edit(expression) }
        }
        for item in fixture.parts { check(try ParameterCode.applying(ParameterCode.generated(item),to:item) == item,"Generated Python round trip") }
        let changed = try edit("part.height_mm / (2 * 8)")
        near(changed.size.wall,0.0015,"parameter arithmetic")
        check(store.editPart("code") { $0 = changed },"code transaction")
        let after = try Verification(store.project,store.scene)
        check(after.status == "PASS" && after.revision != before.revision,"All green under new revision")
        check(try ProjectFile.decode(ProjectFile.data(store.project)) == store.project,"Source persisted")
        store.undo()
        check(try store.project.revision == before.revision,"undo revision")
        store.redo()
        check(try store.project.revision == after.revision,"redo revision")
        var r = Requirement(id:"gap",part:original.id,metric:.clearance,expected:0,other:fixture.parts[1].id)
        check(CheckResult(r,store.scene).status == "UNSUPPORTED","I section is not solid")
        near(boxGap(.zero,V3(2,2,2),V3(5,6,1),V3(7,8,2)),5,"diagonal clearance")
        near(boxGap(.zero,V3(2,2,2),V3(1,1,1),V3(3,3,3)),0,"overlap gap")
        let a = Part.make(.block)
        var b = Part.make(.block)
        b.pose.origin.x = 0.05
        let pair = try Scene.evaluate(Project(title:"two",parts:[a,b]))
        r.part = a.id
        r.other = b.id
        r.expected = 10.001
        check(CheckResult(r,pair).status == "FAIL","tight clearance")
        r.tolerance = 0.002
        check(CheckResult(r,pair).status == "PASS","clearance tolerance")
        r.other = nil
        r.metric = .deflection
        check(CheckResult(r,pair).status == "UNSUPPORTED","No solid FEA")
        r.part = UUID()
        check(CheckResult(r,pair).actual == nil,"No fallback for dangling links")
        let empty = Example.blank.project()
        check(try Verification(empty,Scene()).status == "UNSUPPORTED","No vacuous pass")
        var invalid = fixture
        invalid.requirements?.append(fixture.requirements![0])
        rejects("duplicate rule") { try invalid.validate() }
        if CommandLine.arguments.contains("--kernel") {
            let flange = Example.flange.project()
            let scene = try Scene.evaluate(flange)
            let p = flange.parts[0], feature = p.stack[2]
            var bore = Requirement(id:"bolt",part:p.id,metric:.holeDiameter,expected:10,feature:feature.id,axis:.y)
            check(CheckResult(bore,scene).status == "PASS","regenerated bore diameter")
            bore.metric = .holeU
            bore.expected = -45
            check(CheckResult(bore,scene).status == "PASS","bore location")
            bore.axis = .z
            check(CheckResult(bore,scene).status == "UNSUPPORTED","wrong bore axis")
        }
    }
}
