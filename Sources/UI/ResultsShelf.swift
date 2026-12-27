import SwiftUI

struct Metric: View {
    @Environment(\.colorScheme) private var scheme
    let name: String
    let value: String
    let unit: String
    var tint: Color?
    init(_ name: String, _ value: String, _ unit: String = "", tint: Color? = nil) {
        self.name = name
        self.value = value
        self.unit = unit
        self.tint = tint
    }
    var body: some View {
        let i = Ink(scheme)
        VStack(alignment: .leading, spacing: 7) {
            Text(name).fontUI(12,.medium).foregroundStyle(i.muted).lineLimit(1).minimumScaleFactor(0.75)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).fontUI(18,.semibold).monospacedDigit().foregroundStyle(tint ?? i.label)
                if !unit.isEmpty { Text(unit).fontUI(12.5,.medium).foregroundStyle(i.muted) }
            }.lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(minWidth: 74, maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct ResultsShelf: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let i = Ink(scheme)
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(Shelf.allCases) { tab in
                    let active = store.shelf == tab
                    Button { store.shelf = tab } label: {
                        Text(tab.rawValue).fontUI(12.5,active ? .semibold : .medium)
                            .padding(.horizontal,10).frame(height: 29).contentShape(Rectangle())
                    }
                    .buttonStyle(QuietStyle(active: active)).accessibilityAddTraits(active ? .isSelected : [])
                }
                Spacer(minLength: 0)
                Tool("Hide results", "chevron.down") { store.showShelf = false }
            }.padding(.horizontal,10).frame(height: 39)
            Rule()
            Group {
                switch store.shelf {
                case .properties:
                    if let b = store.body { PropertyShelf(bodyPart: b) }
                    else { Hint("Select a component to inspect its properties.") }
                case .history: HistoryShelf()
                case .console: BuildConsole()
                case .quality:
                    if let b = store.body { MeshShelf(geometry: b.geometry) }
                    else { Hint("Select a component to check its mesh.") }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(i.panel)
        .accessibilityElement(children: .contain).accessibilityLabel("Results and history")
    }
}

struct PropertyShelf: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.studioScale) private var scale
    let bodyPart: Body
    var body: some View {
        let p = bodyPart.geometry.properties
        let i = Ink(scheme)
        GeometryReader { geo in
            let slim = geo.size.width < 550 * scale
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 15) {
                        Metric("Mass", magnitude(bodyPart.mass*1e3), "g", tint: i.accent)
                        Rule(vertical: true).frame(height: 40)
                        Metric("Volume", magnitude(p.volume*1e6), "cm³")
                        Rule(vertical: true).frame(height: 40)
                        Metric("Surface area", magnitude(p.surface*1e4), "cm²")
                        if !slim && bodyPart.part.canStudyBeam {
                            Rule(vertical: true).frame(height: 40)
                            Metric("Inertia Iᶻ", magnitude(bodyPart.part.size.section.inertia*1e12), "mm⁴")
                        }
                    }
                    HStack(spacing: 7) {
                        Image(systemName: "scope").accessibilityHidden(true)
                        Text("Centroid").fontUI(12,.medium)
                        Text(positionLabel(bodyPart.center)).fontUI(12,.regular,mono: true)
                        Spacer()
                        if slim && bodyPart.part.canStudyBeam {
                            Text("Iᶻ " + magnitude(bodyPart.part.size.section.inertia*1e12) + " mm⁴")
                                .fontUI(11.5,.medium).lineLimit(1).minimumScaleFactor(0.75)
                        } else { Text(p.source).fontUI(11.5,.medium) }
                    }.foregroundStyle(i.muted).accessibilityElement(children: .combine)
                }
                .frame(minWidth: max(geo.size.width-36,0),alignment: .leading)
                .padding(.horizontal, 18).padding(.vertical, 13)
            }
        }
    }
}

struct HistoryShelf: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let i = Ink(scheme)
        ScrollView(.horizontal) {
            HStack(spacing: 7) {
                ForEach(0...store.history.past.count, id: \.self) { index in
                    let active = index == store.history.past.count
                    Button {
                        let steps = store.history.past.count - index
                        if steps > 0 { for _ in 0..<steps { store.undo() } }
                    } label: {
                        VStack(alignment: .leading,spacing: 6) {
                            Text(index == 0 ? "BASE" : "STEP \(index)").fontUI(10,.bold,mono: true)
                            Text(index == 0 ? "Document" : store.history.past[index-1].title).fontUI(12,.medium)
                                .lineLimit(1)
                        }.padding(9).contentShape(Rectangle())
                    }.buttonStyle(QuietStyle(active: active))
                        .accessibilityHint("Undo later changes")
                    if !active { Image(systemName: "chevron.right").foregroundStyle(i.quiet) }
                }
                if let next = store.history.future.last {
                    Tool("Redo " + next.title,"arrow.uturn.forward", words: true) { store.redo() }
                }
            }.padding(.horizontal, 10).frame(minHeight: 68)
        }
    }
}

struct MeshShelf: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let geometry: Geometry
    var body: some View {
        let q = geometry.mesh.quality
        let i = Ink(scheme)
        ScrollView([.horizontal,.vertical]) {
            HStack(spacing: 14) {
                Metric("Triangles", "\(q.triangles)")
                Metric("Topology", q.closed ? "Closed" : "Check", tint: q.closed ? i.green : i.orange)
                Metric("Min. shape", number(q.minimumShape, places: 5))
                Metric("Volume Δ", magnitude((q.volume/geometry.properties.volume - 1)*100), "%")
                Tool("Toggle mesh","square.grid.3x3", active: store.display.mode == .mesh) {
                    store.display.mode = store.display.mode == .mesh ? .edges : .mesh
                }
            }
            .help("Shape = 4√3 × triangle area divided by the sum of squared edge lengths. Equilateral = 1.")
            .padding(.horizontal, 15).padding(.vertical, 12)
            Text("\(q.openEdges) open or non-manifold edges · \(q.inconsistent) winding errors · \(q.degenerate) degenerate faces")
                .fontUI(11.5).foregroundStyle(i.muted)
        }
    }
}
