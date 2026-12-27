import SwiftUI

struct SketchEditor: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var draft: SketchDraft
    let editing: Bool

    init(part: Part?) {
        var initial = SketchDraft()
        if let part, let sketch = part.sketch {
            initial.sketch = sketch
            initial.depth = part.size.width
            initial.fit()
        }
        self.editing = part != nil
        _draft = State(initialValue: initial)
    }

    var body: some View {
        let i = Ink(scheme)
        VStack(spacing: 0) {
            HStack(spacing: 3) {
                Tool("Point","smallcircle.filled.circle",active:draft.placingPoints,words:store.textScale <= 1.1) {
                    draft.pending = nil
                    draft.placingPoints.toggle()
                    draft.message = nil
                }
                ForEach(SketchKind.allCases) { kind in
                    Tool(kind.rawValue,kind.icon,active:kind == draft.tool && !draft.placingPoints,words:store.textScale <= 1.1) {
                        draft.pending = nil
                        draft.message = nil
                        draft.placingPoints = false
                        draft.tool = kind
                    }
                }
                Spacer()
                Tool("Remove last edge","arrow.uturn.backward") { draft.removeLast() }
                    .disabled(draft.sketch.entities.isEmpty && draft.pending == nil)
                Tool("Clear","trash",words:true) { draft = SketchDraft() }
                Tool("L profile","square.on.square",words:true) { draft = SketchDraft.bracket() }
            }.padding(10)
            Rule()
            HStack(spacing:0) {
                SketchBoard(draft:$draft)
                Rule(vertical:true)
                ScrollView {
                    VStack(alignment:.leading,spacing:10) {
                        if draft.placingPoints {
                            PanelTitle("Construction points")
                            Hint("Click to add a snap point. Edges can snap to its position. These points do not contribute area.")
                            Button("Add origin point") { draft.addPoint(.zero) }
                            ForEach(draft.sketch.points.indices,id:\.self) { n in
                                HStack {
                                    Text("P"+String(n+1)).fontUI(12,.semibold)
                                    Spacer()
                                    Button("Remove") {
                                        if draft.sketch.points.indices.contains(n) { draft.sketch.points.remove(at:n) }
                                    }
                                }
                                ForEach(0..<2,id:\.self) { axis in
                                    NumberRow(axis == 0 ? "Point X" : "Point Y",draft.sketch.points[n][axis]*1000) { value in
                                        guard draft.sketch.points.indices.contains(n) else { return }
                                        draft.sketch.points[n][axis] = value/1000
                                        draft.message = nil
                                    }
                                }
                            }
                        } else {
                        PanelTitle("Elements")
                        if draft.sketch.entities.isEmpty {
                            Hint("Draw with two clicks or a drag. A chain starts each new segment at the previous end.")
                            Button("Insert at centre") {
                                let second = draft.tool == .rectangle ? V2(0.03,0.02) : V2(0.025,0)
                                let first = draft.tool == .rectangle ? -second : V2.zero
                                draft.add(start:first,end:second)
                            }
                            Hint("Insert a shape and edit its coordinates for keyboard-only construction.")
                        } else {
                            segmentButtons
                            let solved = draft.solved
                            if solved.indices.contains(draft.selected) {
                                ConstraintEditor(draft:$draft, resolved:solved[draft.selected]).id(solved[draft.selected].id)
                            }
                            if let previous = solved.last, !previous.kind.closed && !previous.closesLoop {
                                Button("Append segment") {
                                    let selected = draft.tool
                                    if draft.tool.closed { draft.tool = .line }
                                    draft.add(start:previous.end,end:previous.end + V2(0.01,0.01))
                                    draft.tool = selected
                                }
                            }
                        }
                        Rule()
                        }
                        PanelTitle("Construction")
                        NumberRow("Depth Z",draft.depth*1000) { mm in
                            if (0.01...10000).contains(mm) { draft.depth = mm/1000; draft.message = nil }
                            else { draft.message = "Choose a depth from 0.01 to 10,000 mm." }
                        }
                        NumberRow("Grid",draft.spacing*1000) { spacing in
                            if (0.01...100).contains(spacing) { draft.spacing = spacing/1000; draft.message = nil }
                            else { draft.message = "Choose a grid interval from 0.01 to 100 mm." }
                        }
                        Hint("Curved outlines are faceted with up to 96 chords per turn.")
                    }.padding(14)
                }.frame(width:287)
            }.frame(height:411)
            Rule()
            HStack(spacing: 12) {
                if let problem = draft.info {
                    Hint(problem,warning:true)
                } else if let path = draft.validLoop, let props = try? ProfileMetrics(path) {
                    Image(systemName:"checkmark.circle.fill").foregroundStyle(i.green)
                    Text("Closed   ·   " + magnitude(props.area*1e6) + " mm²   ·   " + magnitude(props.area*draft.depth*1e6) + " cm³")
                        .fontUI(12.5,.medium).monospacedDigit()
                } else {
                    Hint("One closed outline per solid. Use lines and arcs or a closed shape.")
                }
                Spacer(minLength:4)
                Button("Close loop") { draft.close() }.disabled(draft.sketch.entities.isEmpty || draft.validLoop != nil)
                Button(editing ? "Update profile" : "Extrude") {
                    if store.commitSketch(draft.sketch,depth:draft.depth) { store.sheet = nil }
                }.buttonStyle(.borderedProminent).disabled(draft.validLoop == nil)
            }.padding(.horizontal,15).frame(height:59)
        }
    }

    @ViewBuilder private var segmentButtons: some View {
        let items = Array(draft.sketch.entities.enumerated())
        if items.count>8 {
            StudioChoice(label:"Sketch element",selection:draft.selected,options:items.map { ($0.offset,"\($0.offset+1) · "+$0.element.kind.rawValue) }) { j in
                draft.selected = j
                draft.message = nil
            }
        } else {
            let count = items.count<=4 ? max(1,items.count) : (items.count+1)/2
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:count),spacing:4) {
                ForEach(items,id:\.element.id) { j,e in
                    Button { draft.selected = j; draft.message = nil } label: {
                        HStack(spacing:4) {
                            Image(systemName:e.kind.icon)
                            Text("\(j+1)").fontUI(12,.semibold)
                        }.frame(maxWidth:.infinity,minHeight:28).contentShape(Rectangle())
                    }.buttonStyle(QuietStyle(active:draft.selected==j))
                        .accessibilityLabel("\(e.kind.rawValue) \(j+1)")
                        .accessibilityAddTraits(draft.selected==j ? .isSelected : [])
                }
            }
        }
    }
}

struct ConstraintEditor: View {
    @Binding var draft: SketchDraft
    let resolved: SketchEntity
    private var raw: SketchEntity { draft.sketch.entities.indices.contains(draft.selected) ? draft.sketch.entities[draft.selected] : resolved }
    private var refs: [SketchEntity] { Array(draft.sketch.entities.prefix(draft.selected)) }

    var body: some View {
        let e = raw
        VStack(alignment:.leading,spacing:8) {
            Text("\(e.kind.rawValue) \(draft.selected+1)").fontUI(14,.semibold)
            if !e.kind.closed && draft.selected > 0 {
                Toggle("Coincident start",isOn:toggle(\.joinPrevious)).disabled(e.closesLoop)
            }
            if !e.joinPrevious {
                coordinate("Start X",\.start,0)
                coordinate("Start Y",\.start,1)
            }
            if e.closesLoop { Hint("End coincides with the first point.") }
            else if e.kind == .rectangle {
                coordinate("End X",\.end,0)
                coordinate("End Y",\.end,1)
            } else {
                lengthRow
                if e.direction == .free {
                    NumberRow("Angle",resolved.angle * 180 / .pi,"°",by:5) { n in
                        let angle = n * .pi / 180
                        draft.edit { v in v.end = v.start + V2(cos(angle),sin(angle))*resolved.length }
                    }
                }
                if !e.kind.closed { rules }
                if e.kind == .polygon {
                    StudioCounter(name:"Sides",value:e.sides,range:3...32) { n in draft.edit { $0.sides = n } }
                }
            }
            if e.kind == .arc {
                NumberRow("Signed rise",e.rise*1000) { n in draft.edit { $0.rise = n/1000 } }
                Hint("Arc constraints apply to the chord. Positive rise bends left of the chord.")
            }
            if !e.kind.closed { KeyValue("End X, Y",millimetres(resolved.end.x)+", "+millimetres(resolved.end.y)) }
        }.fontUI(12.5)
    }

    private func coordinate(_ label: String, _ path: WritableKeyPath<SketchEntity,V2>, _ axis: Int) -> some View {
        NumberRow(label,raw[keyPath:path][axis]*1000) { n in
            draft.edit { $0[keyPath:path][axis] = n / 1000 }
        }
    }
    private func toggle(_ key: WritableKeyPath<SketchEntity,Bool>) -> Binding<Bool> {
        Binding(get:{ raw[keyPath:key] },set:{ value in draft.edit { $0[keyPath:key] = value } })
    }
    private var lengthRow: some View {
        NumberRow(raw.kind.closed ? "Radius" : raw.kind == .arc ? "Chord" : "Length",resolved.length * 1000) { n in
            guard n >= 0.01 else { draft.message = "Choose a positive dimension of at least 0.01 mm."; return }
            draft.edit { v in
                let d = (v.end - v.start) / max(v.length,1e-12)
                v.end = v.start + d * (n/1000)
                if !v.kind.closed { v.fixedLength = n/1000 }
            }
        }.disabled(raw.sameLength)
    }
    private var rules: some View {
        VStack(alignment:.leading,spacing:7) {
            ChoiceRow("Direction") {
                let options = DirectionRule.allCases.filter { !$0.relational || !refs.isEmpty }.map { ($0,$0.rawValue) }
                StudioChoice(label:"Direction rule",selection:raw.direction,options:options) { value in
                    let source = refs.last?.id
                    draft.edit {
                        $0.direction = value
                        if value.relational && $0.reference == nil { $0.reference = source }
                    }
                }
            }
            if raw.direction != .free { Toggle("Reverse direction",isOn:toggle(\.reverse)) }
            if !refs.isEmpty {
                Toggle("Equal length",isOn:Binding(get:{ raw.sameLength },set:{ flag in
                    let source = refs.last?.id
                    draft.edit {
                        $0.sameLength = flag
                        if flag { $0.fixedLength = nil; if $0.reference == nil { $0.reference = source } }
                    }
                }))
                if raw.direction.relational || raw.sameLength {
                    ChoiceRow("Reference") {
                        let options = refs.enumerated().map { (Optional($0.element.id),"Edge \($0.offset+1)") }
                        StudioChoice(label:"Reference segment",selection:raw.reference,options:options) { id in
                            draft.edit { $0.reference = id }
                        }
                    }
                }
            }
            if !raw.sameLength {
                Toggle("Fixed dimension",isOn:Binding(get:{ raw.fixedLength != nil },set:{ on in
                    draft.edit { $0.fixedLength = on ? resolved.length : nil }
                }))
            }
        }
    }
}
