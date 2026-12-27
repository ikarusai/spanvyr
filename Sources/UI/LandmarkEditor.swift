import SwiftUI

/// Keyboard alternative to surface picking. The same world points feed the viewport ruler.
struct LandmarkEditor: View {
    @Environment(StudioStore.self) private var store
    @State private var selectedIndex: Int?
    @State private var anchor = Anchor.center
    @State private var kind = Kind.datum
    @State private var vertex = 1

    private enum Kind:String,Identifiable,CaseIterable {
        case datum = "Datum", mass = "Mass centre", vertex = "Mesh vertex"
        var id:Self { self }
    }
    private var site:Landmark {
        switch kind {
        case .datum: .datum(anchor)
        case .mass: .massCentre
        case .vertex: .vertex(vertex)
        }
    }
    private func coordinates(_ p:V3) -> String {
        [p.x,p.y,p.z].map { number($0*1000,places:4) }.joined(separator:", ") + " mm"
    }
    private func label(_ b:Body) -> String {
        b.part.name + (b.instance == 0 ? "" : " · Copy \(b.instance)")
    }

    var body:some View {
        let bodies = store.scene.visible
        let index = selectedIndex ?? bodies.firstIndex(where:{ $0.part.id == store.selection }) ?? 0
        VStack(alignment:.leading,spacing:14) {
            if bodies.indices.contains(index) {
                let b = bodies[index]
                let choices = Anchor.choices(b.part)
                Picker("Component",selection:Binding(get:{ index },set:{ n in
                    selectedIndex = n
                    anchor = .center
                    vertex = 1
                })) {
                    ForEach(bodies.indices,id:\.self) { n in Text("\(n+1) · " + label(bodies[n])).tag(n) }
                }
                Picker("Point type",selection:$kind) {
                    ForEach(Kind.allCases) { option in Text(option.rawValue).tag(option) }
                }.pickerStyle(.segmented)
                switch kind {
                case .datum:
                    Picker("Local datum",selection:$anchor) {
                        ForEach(choices) { item in Text(item.rawValue).tag(item) }
                    }
                    Hint("Datums refer to the original part envelope. A point can lie in a void or inside the solid.")
                case .mass:
                    Hint("The mass centre includes the current features. It may lie outside the material.")
                case .vertex:
                    let count = b.geometry.mesh.vertices.count
                    NumberRow("Vertex of \(count)",Double(vertex),"") { value in
                        if let row = Int(exactly:value), row>0 && row<=count { vertex = row }
                        else { store.error = "Enter a whole number between 1 and \(count)." }
                    }
                    Hint("A vertex belongs to the current display mesh. Changing geometry can change vertex numbering.")
                }
                Rule()
                if let p = try? site.point(on:b) {
                    let first = store.measures.count==1 ? store.measures.first : nil
                    if let first {
                        KeyValue("First point",coordinates(first))
                        KeyValue("Distance",millimetres((first-p).norm,places:5))
                    }
                    KeyValue("World X, Y, Z",coordinates(p))
                    HStack {
                        Spacer()
                        Button(first == nil ? "Set first point" : "Set second point") {
                            store.measure(p)
                            store.sheet = nil
                        }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    }
                }
            }
        }.padding(20)
    }
}
