import Foundation

/// A sandboxed teaching model. Only the explicit open action turns the exercise into a project.
struct BeamLesson:Equatable,Sendable {
    enum Guess:String,Identifiable,CaseIterable,Sendable {
        case half = "Half", quarter = "One quarter", eighth = "One eighth"
        var id:Self { self }
    }
    var prediction:Guess?
    var depth:Int = 12
    var force:Double = 5
    mutating func choose(_ guess:Guess) {
        prediction = guess
        depth = 24
    }
    private func input(_ value:Int) throws -> BeamInput {
        try require((12...24).contains(value) && (1...10).contains(force),"Explore depths of 12 to 24 mm and loads of 1 to 10 N.")
        let size = Dimensions(length:0.24,width:0.03,height:Double(value)/1000,wall:0.002)
        return BeamInput(size:size,material:.pla,load:BeamCase(force:force))
    }
    func solve() throws -> (base:BeamSolution,adjusted:BeamSolution) {
        try (BeamSolution(input(12)),BeamSolution(input(depth)))
    }
    func project() throws -> Project {
        let cases = try solve()
        var p = Part.make(.beam)
        p.name = "Depth study"
        p.size = cases.adjusted.input.size
        p.material = cases.adjusted.input.material
        p.load = cases.adjusted.load
        var result = Project(title:"Beam depth lesson",parts:[p],
            note:"Computed lesson. The reference depth is 12 mm. Adjust the section and test the cubic stiffness law.")
        result.variants.append(Variant(name:"12 mm reference",input:cases.base.input))
        if depth != 12 { result.variants.append(Variant(name:"\(depth) mm study",input:cases.adjusted.input)) }
        try result.validate()
        return result
    }
}
