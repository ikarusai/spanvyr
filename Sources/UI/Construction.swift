import SwiftUI
import UniformTypeIdentifiers
import simd

extension StudioStore {
    func importDXF() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension:"dxf") ?? .data]
        panel.message = "One closed straight LWPOLYLINE in XY with declared units. Imports as an editable 10 mm extrusion."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let sketch = try DXF.profile(ProjectFile.readBytes(url))
            sketchTarget = nil
            workspace = .design
            if commitSketch(sketch,depth:0.01) { message = "Imported DXF · edit the profile or depth in Geometry" }
        } catch { self.error = error.localizedDescription }
    }
}

struct ConstructionControls:View {
    @Environment(StudioStore.self) private var store
    let part: Part
    @State private var plane = Axis.z
    @State private var offset = 0.0
    @State private var relative = true
    @State private var point = V3.zero
    var body:some View {
        PanelGroup("Construction plane",open:false) {
            Picker("Normal",selection:$plane) {
                Text("YZ").tag(Axis.x)
                Text("ZX").tag(Axis.y)
                Text("XY").tag(Axis.z)
            }.pickerStyle(.segmented)
            Toggle("Use selected coordinates",isOn:$relative)
            NumberRow("Offset",offset,"mm") { offset = $0 }
            Hint("Create a profile with its centre plane on this datum. The placement is copied once. Rotate or reposition it in Placement.")
            Button("New profile on plane") {
                let reference = relative ? store.scene.frames[part.id] ?? Frame() : Frame()
                var p = Part.make(.sketch)
                p.name = store.project.numbered("Plane profile")
                p.pose = constructionFrame(reference,normal:plane,offset:offset/1000).pose
                if store.transact("Construct profile", { $0.project.parts.append(p); $0.selected = p.id }) { store.fit() }
            }
            Hint("Reference point in this plane’s coordinates")
            ForEach(Axis.allCases) { a in
                NumberRow(a.rawValue+" local",point[a.index]*1000,"mm") { point[a.index] = $0/1000 }
            }
            let reference = relative ? store.scene.frames[part.id] ?? Frame() : Frame()
            let world = constructionFrame(reference,normal:plane,offset:offset/1000).point(point)
            KeyValue("World",positionLabel(world))
            Button("Measure from point") { store.pointer = .measure; store.measures = []; store.measure(world) }
                .disabled(!world.finite || world.largest > 1000)
        }
    }
}
