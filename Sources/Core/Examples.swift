import Foundation

enum Example: String, Identifiable, CaseIterable {
    case gantry = "Adjustable gantry"
    case rig = "Flexure rig", coupon = "EPQ coupon", bracket = "Angle bracket", flange = "Bearing plate", bridge = "Warren bridge", blank = "Empty project", fixture = "Beam fixture"
    var id: Self { self }
    var description: String {
        switch self {
        case .gantry: "Use Parameters to adjust rail length and guide clearance, then compare three loading conditions."
        case .fixture: "Change the wall to 1.5 mm to meet both mass and displacement limits."
        case .rig: "A multi-part fixture with a replaceable I-section beam."
        case .bridge: "13 joints, 23 axial members and one applied load."
        case .flange: "Local OCCT · radiused plate, four bolt holes and a central bore."
        case .bracket: "An extruded L section with driven edges."
        case .coupon: "100 × 20 × 11 mm. Analytical reference only."
        case .blank: "Start with a clear workspace."
        }
    }
    func project() -> Project {
        var project: Project
        switch self {
        case .gantry: return Self.gantryProject()
        case .fixture:
            var fixture = Example.rig.project()
            fixture.title = rawValue
            fixture.version = 2
            let key = fixture.parts[0].id
            fixture.parts[0].size.wall = 0.001
            fixture.requirements = [
                Requirement(id:"Tip travel",part:key,metric:.deflection,expected:1,tolerance:0.001),
                Requirement(id:"Beam mass",part:key,metric:.mass,expected:50,tolerance:0.01),
                Requirement(id:"Span envelope",part:key,metric:.length,expected:240,tolerance:0.01),
                Requirement(id:"Width envelope",part:key,metric:.width,expected:38,tolerance:0.01),
                Requirement(id:"Height envelope",part:key,metric:.height,expected:24,tolerance:0.01)
            ]
            fixture.settings = SearchSpec(maxMass:0.05)
            return fixture
        case .blank: return Project(title: "Untitled", parts: [])
        case .coupon:
            var p = Part.make(.beam)
            p.size = Dimensions(length: 0.1, width: 0.02, height: 0.011, wall: 0.002)
            p.name = "Reference bar"
            p.material = .coupon
            project = Project(title: rawValue, parts: [p], note: "Synthetic analytical example. No measured data.")
        case .bracket:
            var p = Part.make(.sketch)
            p.name = "Angle section"
            var sketch = SketchDraft.bracket().sketch
            for j in sketch.entities.indices {
                sketch.entities[j].id = UUID(uuidString:String(format:"45712110-C197-4AC0-8041-4400%08d", j))!
            }
            p.sketch = sketch
            project = Project(title:rawValue,parts:[p],note:"One 18 mm extrusion. Try varying the dimensions in Edit sketch.")
        case .bridge:
            project = Project(title:rawValue,parts:[Part.make(.truss)],note:"Planar ideal pin joints. Axial bars only. No out-of-plane stability or buckling model.")
        case .flange:
            var p = Part.make(.plate)
            p.name = "Bearing plate"
            p.finish = .cobalt
            p.size = Dimensions(length:0.12,width:0.075,height:0.012)
            var ops = [Feature(kind:.fillet,amount:0.01),Feature(kind:.hole,amount:0.016)]
            for x in [-0.045,0.045] {
                for z in [-0.024,0.024] { ops.append(Feature(kind:.hole,amount:0.005,offset:V2(x,z))) }
            }
            for j in ops.indices {
                ops[j].id = UUID(uuidString:String(format:"45712110-C197-4AC0-8041-5500%08d", j))!
            }
            p.stack = ops
            project = Project(title:rawValue,parts:[p],note:"Concept bearing plate. All holes are along Y. Requires local FreeCAD.")
        case .rig: project = Self.rigProject()
        }
        // Menu order must never change the identity of an existing sample.
        let series: Int = switch self {
        case .rig: 0
        case .coupon: 1
        case .bracket: 2
        case .flange: 3
        case .bridge: 4
        case .blank,.fixture,.gantry: 5
        }
        func stableID(_ index: Int) -> UUID {
            UUID(uuidString: String(format: "45712110-C197-4AC0-8041-%04d%08d", series, index))!
        }
        project.id = stableID(0)
        for i in project.parts.indices { project.parts[i].id = stableID(i + 1) }
        if self == .rig {
            // Primary datums. Keep the steel support fixed and drive the hanger from the free face.
            let anchor = project.parts[1]
            let beam = project.parts[0]
            project.parts[0].joint = Joint(parent:anchor.id,parentAnchor:.right,childAnchor:.left)
            project.parts[0].pose.origin = V3(0,0.032,0)
            let start = project.parts.count - 5
            let tipPlate = project.parts[start]
            project.parts[start].joint = Joint(parent:beam.id,parentAnchor:.right,childAnchor:.left)
            project.parts[start].pose.origin = .zero
            for i in (start+1)..<project.parts.count {
                project.parts[i].joint = Joint(parent:tipPlate.id)
                project.parts[i].pose.origin -= tipPlate.pose.origin
            }
            for i in 2..<start {
                project.parts[i].joint = Joint(parent:anchor.id)
                project.parts[i].pose.origin -= anchor.pose.origin
            }
        }
        return project
    }

    /// Design-study fixture, dimensioned in millimetres here and immediately stored in metres.
    private static func rigProject() -> Project {
        var beam = Part.make(.beam)
        beam.name = "Test beam"
        beam.group = "Specimen"
        beam.size = Dimensions(length: 0.24, width: 0.038, height: 0.024, wall: 0.004, profile: .iBeam)
        beam.pose.origin.y = 0.100
        var parts = [beam]
        var group = "Fixed support"
        func box(_ name: String, _ at: V3, _ dims: V3, _ color: Finish, _ kind: Shape = .block) {
            parts.append(Part(name: name, kind: kind, size: Dimensions(length: dims.x/1000, width: dims.z/1000, height: dims.y/1000),
                              pose: Pose(origin: at / 1000), finish: color, group: group))
        }
        func round(_ name: String, _ at: V3, _ r: Double, _ h: Double, _ color: Finish,
                   _ material: Material = .steel, _ angles: V3 = .zero) {
            parts.append(Part(name: name, kind: .cylinder, size: Dimensions(height: h/1000, radius: r/1000),
                              pose: Pose(origin: at / 1000, angles: angles), material: material, finish: color, group: group))
        }
        box("Anchor block", V3(-142, 68, 0), V3(44, 108, 86), .titanium)
        box("Upper jaw", V3(-142, 129, 0), V3(48, 14, 94), .graphite, .plate)
        box("Mounting plate", V3(-133, 9, 0), V3(110, 10, 128), .graphite, .plate)
        box("Foot", V3(-133, 2, 0), V3(104, 4, 122), .titanium, .plate)
        group = "Fasteners"
        for side in [-1.0, 1.0] {
            let label = side > 0 ? "Front" : "Rear"
            round("\(label) collar", V3(-142, 137.5, side*29), 11, 3, .titanium)
            round("\(label) cap", V3(-142, 144, side*29), 8.5, 10, .graphite)
            round("\(label) screw", V3(-142, 150, side*29), 5.5, 2, .titanium)
            for (i, x) in [-175.0, -93.0].enumerated() {
                round("\(label) stud \(i + 1)", V3(x, 18, side*50), 6.5, 8, .titanium)
            }
            round("\(label) pin", V3(-118.5, 100, side*32), 5, 3, .graphite, .steel, V3(0,0,-.pi/2))
        }
        group = "Load hanger"
        box("Tip plate", V3(125, 100, 0), V3(10, 46, 48), .brass, .plate)
        parts[parts.count - 1].material = .brass
        round("Tie rod", V3(125, 65, 0), 3, 24, .titanium)
        round("Load cap", V3(125, 51, 0), 14, 4, .graphite)
        round("Test weight", V3(125, 34, 0), 19, 30, .brass, .brass)
        round("Weight base", V3(125, 17, 0), 17, 4, .graphite)
        return Project(title: "Flexure rig", parts: parts,
                       note: "Concept fixture. The beam study uses the clear span only. Apply a prescribed load independently of the hanger mass.")
    }
}
