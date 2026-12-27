import Foundation

extension Checks {
    mutating func beamTests() throws {
        let source = Example.coupon.project().parts[0]
        var b = try BeamInput(source)
        let fixture = try BeamSolution(b)
        near(fixture.section.inertia * 1e12,6655/3,"EPQ I mm⁴")
        near(fixture.tip*1000,0.6010518407212622,"EPQ deflection mm")
        near(fixture.peakStress/1e6,2.479338842975207,"EPQ stress MPa")
        b.load.force = 20
        near(try BeamSolution(b).tip,2*fixture.tip,"double load")
        b.load.force = 10
        b.size.height *= 2
        near(try BeamSolution(b).tip,fixture.tip/8,"double depth")
        b.load.force = 0
        let zero = try BeamSolution(b)
        check(zero.peakDisplacement == 0 && zero.peakStress == 0 && zero.peakShear == 0,"zero crossing")
        let classic = try BeamSolution(BeamInput(Part.make(.beam)))
        near(classic.tip*1e3,1.5,"0.2 tip")
        near(classic.peakStress/1e6,1.875,"0.2 stress")
        near(classic.peakStrain*1e6,625,"0.2 strain")
        near(classic.mass*1e3,142.848,"0.2 mass")
        for kind in Profile.allCases {
            for length in [0.08,0.1,0.24,0.46] {
                for material in Material.library {
                    let size = Dimensions(length:length,width:0.03,height:0.016,wall:0.002,profile:kind)
                    let old = try Cantilever(section:size.section,length:length,force:10,modulus:material.modulus,density:material.density)
                    let now = try BeamSolution(BeamInput(size:size,material:material))
                    near(now.tipStiffness,old.stiffness,"legacy stiffness")
                    near(now.at(length).slope,old.tipSlope,"legacy tip slope")
                    near(now.peakStress,old.stress,"legacy peak")
                    near(now.peakStrain,old.strain,"legacy strain")
                    near(now.mass,old.mass,"legacy mass")
                    for i in 0...8 {
                        let t = Double(i)/8
                        near(now.at(t*length).displacement,old.deflection(at:t),"legacy curve")
                        near(now.at(t*length).stress,old.stress(at:t),"legacy stress field")
                    }
                }
            }
        }
        b = try BeamInput(source)
        let l = b.size.length, ei = fixture.ei
        b.load = BeamCase(force:0,distributed:135)
        var s = try BeamSolution(b)
        near(s.tip,135*pow(l,4)/(8*ei),"fixed uniform")
        near(s.peakMoment,135*l*l/2,"fixed UDL moment")
        b.load = BeamCase(force:0,couple:0.35)
        s = try BeamSolution(b)
        near(s.tip,0.35*l*l/(2*ei),"end couple")
        near(s.at(0.031).moment,0.35,"constant moment")
        near(s.peakShear,0,"pure moment shear")
        b.load = BeamCase(force:10,fraction:0.3)
        s = try BeamSolution(b)
        near(s.tip,10*0.03*0.03*(3*l-0.03)/(6*ei),"interior point")
        near(s.at(s.a,left:true).shear-s.at(s.a).shear,10,"shear jump")
        near(s.peakMoment,0.3,"partial moment")
        b.load = BeamCase(support:.simple,force:10,fraction:0.5)
        s = try BeamSolution(b)
        near(s.at(l/2).displacement,10*l*l*l/(48*ei),"simply supported centre")
        near(s.bendLocation,l/2,"centre peak")
        near(s.peakMoment,10*l/4,"centre bending")
        near(s.leftReaction,5,"pin reaction")
        near(s.rightReaction,5,"roller reaction")
        near(s.at(0).stress,0,"pin has no moment")
        near(s.at(l).stress,0,"roller has no moment")
        near(s.at(l/2).stress,-fixture.peakStress/4,"top compression")
        b.load = BeamCase(support:.simple,force:0,distributed:135)
        s = try BeamSolution(b)
        near(s.peakDisplacement,5*135*pow(l,4)/(384*ei),"simply supported UDL")
        near(s.peakMoment,135*l*l/8,"simply supported UDL moment")
        b.load = BeamCase(support:.simple,force:0,couple:0.4)
        s = try BeamSolution(b)
        near(s.leftReaction,-4,"uplift")
        near(s.rightReaction,4,"end couple reaction")
        near(s.bendLocation,l/sqrt(3.0),"end moment stationary point")
        near(s.at(l/2).displacement,-0.4*l*l/(16*ei),"couple midspan lift")
        for support in Supports.allCases {
            for fraction in [0.0,0.1,0.28,0.5,0.86,1] {
                for force in [-12.0,0,8.5] {
                    for (q,m) in [(0.0,0.0),(-120,1.4),(80,-0.1)] {
                        b.load = BeamCase(support:support,force:force,fraction:fraction,distributed:q,couple:m)
                        let result = try BeamSolution(b)
                        near(result.leftReaction+result.rightReaction,force+q*l,"vertical equilibrium")
                        near(result.rootMoment+result.rightReaction*l,force*fraction*l+q*l*l/2+m,"rotational equilibrium")
                        let samples = result.samples(257)
                        let w = samples.map { abs($0.displacement) }.max() ?? -1
                        let moment = samples.map { abs($0.moment) }.max() ?? -1
                        near(result.peakDisplacement,w,"deflection bound")
                        near(result.peakMoment,moment,"moment bound")
                        if result.bendLocation > 1e-10 && result.bendLocation < l - 1e-10 {
                            near(result.at(result.bendLocation).slope,0,"stationary bend")
                        }
                    }
                }
            }
        }
        b.load = BeamCase(support:.simple,force:5,fraction:1)
        s = try BeamSolution(b)
        check(s.peakDisplacement==0 && s.peakStress==0 && s.peakShear==0 && s.stiffness==nil,"load at roller")
        // Independent unit-load work over just the loaded segment, including a near-support case.
        b.load = BeamCase(force:10,fraction:1e-9)
        let tiny = try BeamSolution(b)
        near(tiny.tip,9.015777607813675e-22,"near-clamp tip cancellation",absTol:0,relTol:1e-12)
        near(tiny.at(tiny.a).displacement,6.010518407212622e-31,"near-clamp load point",absTol:0,relTol:1e-12)
        near(tiny.at(l).slope,10*1e-20/(2*ei),"near-clamp rotation",absTol:0,relTol:1e-12)
        near(tiny.bendLocation,l,"tiny tip is physical maximum")
        b.load = BeamCase(force:1e6,fraction:0,distributed:1e-9)
        let pointOnClamp = try BeamSolution(b)
        near(pointOnClamp.tip,1e-9*pow(l,4)/(8*ei),"clamp point cannot mask tiny UDL",absTol:0,relTol:1e-12)
        for support in Supports.allCases {
            b.load = BeamCase(support:support,force:333333.333333,fraction:0)
            let pointOnLeft = try BeamSolution(b)
            check(pointOnLeft.peakMoment==0 && pointOnLeft.peakDisplacement==0 && pointOnLeft.at(l*0.51).slope==0,"point on left support contributes exactly zero")
        }
        b.load = BeamCase(support:.simple,force:10,fraction:1e-9)
        let nearPin = try BeamSolution(b)
        near(nearPin.at(l/2).displacement,10*1e-10*(3*l*l-4e-20)/(48*ei),"near-pin midspan from virtual work",absTol:0,relTol:1e-12)
        for fraction in [1e-14,1.0 - 1e-14] {
            b.load = BeamCase(support:.simple,force:10,fraction:fraction)
            let station = try BeamSolution(b)
            let data = station.samples(3,jumps:true)
            check(data.first?.x==0 && data.last?.x == l,"close load preserves both supports")
            let values = data.filter { $0.x == station.a }
            check(values.count==2,"close shear jump has two limits")
            near(values[0].shear-values[1].shear,10,"close shear jump magnitude")
        }
        b.load = BeamCase(support:.simple,force:0,couple:0.4)
        check(try BeamSolution(b).warnings.contains(where:{ $0.contains("hold-down") }),"uplift explanation")
        var p = source
        p.stack = [Feature(kind:.hole)]
        rejects("modified beam") { try BeamInput(p) }
        for bad in [Double.nan,-Double.infinity,-1,1.01] {
            b.load.fraction = bad
            rejects("position outside span") { try BeamSolution(b) }
        }
        b.load.fraction = 1
        b.material.poisson = 0.5
        rejects("incompressible model unsupported") { try BeamSolution(b) }
        near(try checked(realRoots(1,-1,1e-20).min()),1e-20,"stable small root",absTol:1e-30)
    }
}
