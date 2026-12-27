import Foundation

extension Checks {
    mutating func tableTests() throws {
        func save(_ name:String,_ data:Data) throws {
            try data.write(to:URL(fileURLWithPath:"Build/"+name+".csv"))
        }
        var doc = mirroredSpecimen()
        doc.parts[0].name = "A \"B\", C"
        var extra = Part.make(.sphere)
        extra.name = "  +2"
        extra.group = "=10"
        extra.material.name = " @Start"
        doc.parts.append(extra)
        let bill = try Tables.bill(Inventory(Scene.evaluate(doc)))
        try save("Bill",bill)
        check(CSVTable.label("a\",c")=="\"a\"\",c\"","embedded commas and quotes")
        for value in ["+2","-1","=1","   @before","＋5","＝8"] {
            check(CSVTable.label(value).hasPrefix("\"'"),"quoted and guarded spreadsheet text")
        }
        var invalid = CSVTable(["a","b"])
        rejects("bad column count") { try invalid.row(["a"]) }
        rejects("no BOM") { try Tables.bill(Inventory(Scene())) }
        rejects("no simulation") { try Tables.study(.none("Unsupported")) }
        rejects("no readings") { try Tables.experiments([]) }
        rejects("no variants") { try Tables.variants([]) }
        let coupon = Example.coupon.project().parts[0]
        let input = try BeamInput(coupon)
        try save("Beam",Tables.study(Study(part:coupon)))
        var mixed = input
        mixed.load = BeamCase(support:.simple,force:17,fraction:0.375,distributed:15,couple:-0.2)
        try save("Mixed",Tables.study(.beam(try BeamSolution(mixed))))
        var frame = Part.make(.truss)
        frame.truss = .triangle
        try save("Truss",Tables.study(Study(part:frame)))
        try save("Warren",Tables.study(Study(part:Example.bridge.project().parts.first)))
        var readings = try Reading.demonstration(input,specimen:coupon.name)
        // All fixtures in this exported test set are synthetic, including the zero-load case.
        var zero = readings[0]
        zero.id = UUID()
        zero.input.load = BeamCase(force:0)
        zero.name = "Synthetic zero"
        zero.raw = -0.001
        readings.append(zero)
        try save("Experiments",Tables.experiments(readings))
        try save("Variants",Tables.variants([Variant(name:"=4",input:input),Variant(name:"Comparison",input:mixed)]))
        let search = try Sweep(Challenge.light.input,Challenge.light.spec)
        try save("Sweep",Tables.sweep(search))
        check(try Tables.sweep(search) == Tables.sweep(search),"deterministic sweep CSV")
    }
}
