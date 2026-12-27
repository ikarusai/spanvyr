import Foundation

extension Example {
    /// A nominal pin-and-roller crossbeam. The hardware is visible context.
    /// The three analytical load cases are independently specified.
    static func gantryProject() -> Project {
        func key(_ order:Int) -> UUID {
            UUID(uuidString:String(format:"E70A05D0-4EFD-4B58-8721-1270%08d",order))!
        }
        var parts = [Part]()
        var book = ParameterBook(variables:[
            DesignVariable(name:"span",expression:"320"),
            DesignVariable(name:"rail_width",expression:"34"),
            DesignVariable(name:"running_gap",expression:"-1"),
            DesignVariable(name:"half",expression:"span / 2"),
            DesignVariable(name:"carriage",expression:"span / 10"),
            DesignVariable(name:"guide",expression:"rail_width / 2 + 3 + running_gap")
        ])
        func add(_ name:String, _ group:String, _ origin:V3, _ dimensions:V3, _ finish:Finish,
                 _ links:[(DrivenField,String)] = [], _ kind:Shape = .block) {
            var p = Part.make(kind)
            p.id = key(parts.count+1)
            p.name = name
            p.group = group
            p.finish = finish
            p.material = kind == .beam ? .pla : (finish == .brass ? .brass : .aluminium)
            p.pose.origin = origin/1000
            p.size = Dimensions(length:dimensions.x/1000,width:dimensions.z/1000,height:dimensions.y/1000)
            for (field,expr) in links { book.links.append(ParameterLink(part:p.id,field:field,expression:expr)) }
            parts.append(p)
        }
        add("Crossbeam","Rail",V3(0,142,0),V3(320,20,34),.cobalt,[(.length,"span"),(.width,"rail_width")],.beam)
        let id = parts[0].id
        parts[0].load = BeamCase(support:.simple,force:30,fraction:0.6)
        parts[0].scenarios = [
            NamedLoad(name:"Centre lift",load:BeamCase(support:.simple,force:40,fraction:0.5),factor:1.25),
            NamedLoad(name:"Distributed",load:BeamCase(support:.simple,force:0,fraction:0.5,distributed:120))
        ]
        for side in [-1.0,1.0] {
            let x = side*160, label = side > 0 ? "Right" : "Left"
            let driver:[(DrivenField,String)] = [(.x,side > 0 ? "half" : "-half")]
            add(label+" foot","Stands",V3(x,7,0),V3(64,14,100),.graphite,driver)
            add(label+" upright","Stands",V3(x,70,0),V3(24,112,36),.titanium,driver)
            add(label+" saddle","Stands",V3(x,129,0),V3(36,6,48),.graphite,driver)
            add(label+" stop","Rail",V3(x-side*6,160,0),V3(12,16,34),.graphite,
                [(.x,side > 0 ? "half - 6" : "-half + 6"),(.width,"rail_width")])
            for direction in [-1.0,1.0] {
                add(label+(direction > 0 ? " front pad" : " back pad"),"Stands",V3(x,17,direction*35),V3(34,6,14),.titanium,driver)
            }
        }
        add("Base plate","Stands",V3(0,-5,0),V3(398,10,120),.titanium,[(.length,"span + 78")],.plate)
        let travel:[(DrivenField,String)] = [(.x,"carriage")]
        add("Sled","Carriage",V3(32,160,0),V3(48,16,62),.brass,travel)
        let front = key(parts.count+1)
        add("Front guide","Carriage",V3(32,141,19),V3(36,22,6),.teal,travel+[(.z,"guide")])
        add("Rear guide","Carriage",V3(32,141,-19),V3(36,22,6),.teal,travel+[(.z,"-guide")])
        add("Yoke","Carriage",V3(32,123,0),V3(48,14,62),.brass,travel)
        add("Stem","Payload",V3(32,95,0),V3(12,42,12),.graphite,travel)
        add("Test mass","Payload",V3(32,60,0),V3(42,28,42),.brass,travel)
        add("Front inlay","Payload",V3(32,60,22),V3(28,12,2),.graphite,travel)
        book.presets = [("Tight fit",320.0,-1.0),("Workshop",320.0,1.5),("Long span",440.0,1.5)].map {
            DesignPreset(name:$0.0,inputs:["span":$0.1,"running_gap":$0.2,"rail_width":34])
        }
        return Project(version:3,id:key(0),title:Example.gantry.rawValue,parts:parts,
                       note:"Tight fit starts with two guide collisions. Workshop provides 1.5 mm nominal guide clearance. The prescribed loads exclude hardware weight.",
                       requirements:[
                        Requirement(id:"Guide clearance",part:id,metric:.clearance,expected:1,tolerance:0.001,other:front),
                        Requirement(id:"Bench footprint",part:key(0),metric:.assemblyX,expected:410,tolerance:0.01),
                        Requirement(id:"Worst travel",part:id,metric:.caseTravel,expected:0.52,tolerance:0.001),
                        Requirement(id:"Worst stress",part:id,metric:.caseStress,expected:2,tolerance:0.001)
                       ],parameters:book)
    }
}
