import Foundation

private struct CountPlugin: EngineeringTool {
    let key = "fixture.count"
    let title = "Count"
    func evaluate(_ input:ToolInput) throws -> ToolOutput {
        ToolOutput(fields:[ToolField("Count",String(input.inventory.count))],explanation:"Production items")
    }
}

extension Checks {
    mutating func extensionTests() throws {
        let home = Example.rig.project()
        let snapshot = try OutputSnapshot(project:home,scene:Scene.evaluate(home),selected:home.parts.first?.id,scope:.assembly)
        let input = snapshot.toolInput
        let tools = ToolRegistry(tools:[CountPlugin()]+ToolRegistry.standard.tools)
        check(try tools.result("fixture.count",input:input).fields.first?.value=="22","third-party-style compile-time extension")
        check(try tools.result("strain-energy",input:input).fields.last?.value=="Consistent","registered energy output")
        rejects("untrusted key") { try tools.result("test.fake",input:input) }
        let duplicate = ToolRegistry(tools:[CountPlugin(),CountPlugin()])
        rejects("duplicate tool key") { try duplicate.result("fixture.count",input:input) }
        let stock = StockTool().group(input.inventory)
        near(stock.reduce(0) { $0+$1.mass },input.inventory.mass,"material shares sum")
        check(stock.reduce(0) { $0+$1.pieces } == 22,"all pieces present")
        check(stock.count == 4,"four distinct materials")
        let energy = EnergyTool()
        near(EnergyTool.gaussian(0,2) { $0*$0*$0*$0 },6.4,"quartic quadrature")
        near(EnergyTool.gaussian(2,2) { _ in 1 },0,"zero width")
        let coupon = try BeamInput(Example.coupon.project().parts[0])
        let checkCoupon = try energy.balance(.beam(BeamSolution(coupon)))
        near(checkCoupon.stored,0.5*10*0.0006010518407212622,"independent tip work")
        for support in Supports.allCases {
            for fraction in [0.0,0.05,0.23,0.5,0.87,1] {
                for load in [BeamCase(support:support,force:-10,fraction:fraction),
                             BeamCase(support:support,force:0,fraction:fraction,distributed:60),
                             BeamCase(support:support,force:13,fraction:fraction,distributed:-48,couple:0.17),
                             BeamCase(support:support,force:0,fraction:fraction,couple:-0.15)] {
                    var c = coupon
                    c.load = load
                    let result = try energy.balance(.beam(BeamSolution(c)))
                    check(result.stored>=0,"nonnegative energy")
                    near(result.stored,result.applied,"generalized work balance",absTol:1e-15)
                }
            }
        }
        let truss = try TrussSolution(Example.bridge.project().parts[0])
        let result = try energy.balance(.truss(truss))
        near(result.stored,result.applied,"truss internal and external work")
        near(result.stored,-60*truss.displacements[3].y,"bridge work from unique applied force")
        rejects("unsupported study") { try energy.balance(.none("unsupported")) }
        rejects("no materials") { try StockTool().evaluate(ToolInput(inventory:Inventory(Scene()),study:.none("none"))) }
    }
}
