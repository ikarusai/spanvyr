import Foundation

/// Dump production numeric values only. The independent process knows no Swift formula or mesh.
func writeReferenceTable(_ url: URL) throws {
    var output = "profile,support,Lmm,Bmm,Hmm,Tmm,E_GPa,density,P,a_pct,q,C,x_pct,A,I,mass,RL,RR,M0,w,M,sigma,epsilon,theta,V\n"
    for (l,b,h,t,e,rho) in [(100.0,20.0,11.0,2.0,2.5,1240.0),(240,30,16,2,3,1240),(625,28,31,3,69,2700)] {
        let material = Material(name:"Analytical",density:rho,modulus:e*1e9,poisson:0.32,limit:50e6)
        for profile in Profile.allCases {
            let d = Dimensions(length:l/1000,width:b/1000,height:h/1000,wall:t/1000,profile:profile)
            for support in Supports.allCases {
                for (f,percent,q,c) in [(10.0,100.0,0.0,0.0),(20,100,0,0),(0,75,0,0),(0,0,144,0),
                                         (-4,50,0,-0.25),(3,0,0,0),(16,37,-52,0.375),(21,89,35,-0.52),
                                         (10,1e-7,0,0),(1e6,0,1e-9,0),(1e6,100,1e-9,0),(4.25,99.999,0,0)] {
                    let load = BeamCase(support:support,force:f,fraction:percent/100,distributed:q,couple:c)
                    let s = try BeamSolution(BeamInput(size:d,material:material,load:load))
                    for x in [0.0,1e-7,5,19,33,37,50,68,89,93,99.999,100] {
                        let p = s.at(x/100*d.length)
                        let numbers = [l,b,h,t,e,rho,f,percent,q,c,x,d.section.area,d.section.inertia,s.mass,
                                       s.leftReaction,s.rightReaction,s.rootMoment,p.displacement,p.moment,p.stress,p.strain,p.slope,p.shear]
                        output += profile.rawValue + "," + support.rawValue + "," + numbers.map { String($0) }.joined(separator:",") + "\n"
                    }
                }
            }
        }
    }
    try output.write(to:url,atomically:true,encoding:.utf8)
}
