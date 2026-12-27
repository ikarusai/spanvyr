import SwiftUI

struct ExploreSpace: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let i = Ink(scheme)
        VStack(spacing:0) {
            HStack {
                ForEach(Exploration.allCases) { mode in
                    Button { store.exploration = mode } label: {
                        Text(mode.rawValue).fontUI(12.5,.medium).padding(.horizontal,9).frame(height:30).contentShape(Rectangle())
                    }.buttonStyle(QuietStyle(active:store.exploration == mode))
                        .accessibilityAddTraits(store.exploration==mode ? .isSelected : [])
                }
                Spacer(minLength:0)
            }.padding(.horizontal,13).frame(height:46).background(i.panel)
            Rule()
            if let b = store.beam {
                switch store.exploration {
                case .search:
                    if let sweep = store.currentSweep { DesignSpacePlot(sweep:sweep,baseline:b) }
                    else { loading }
                case .sensitivity: SensitivityView(beam:b)
                case .compare: ComparisonView(beam:b)
                case .challenge:
                    if let sweep = store.currentSweep { ChallengeView(beam:b,sweep:sweep) }
                    else { loading }
                }
            } else {
                EmptyPanel(icon:"cube",title:"Select a beam",
                           text:"Search and compare straight, uniform beams. Choose one in the hierarchy or add a new beam.")
                    .frame(maxHeight:.infinity)
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .background(i.base)
        .task(id:store.searchKey) { await store.runSearch(store.searchKey) }
    }
    @ViewBuilder private var loading: some View {
        if let issue = store.searchError {
            EmptyPanel(icon:"exclamationmark.triangle",title:"Check the search",text:issue).frame(maxHeight:.infinity)
        } else {
            ProgressView("Evaluating section grid…").frame(maxWidth:.infinity,maxHeight:.infinity)
        }
    }
}

struct ExploreTools: View {
    @Environment(StudioStore.self) private var store
    var compact: Bool
    var body: some View {
        if let b = store.beam {
            Tool("Save variant","bookmark",words:true) { store.saveVariant(b.input) }
            Tool("Compare","rectangle.split.3x1",active:store.exploration == .compare,words:!compact) { store.exploration = .compare }
            Tool("Challenge","flag.checkered",active:store.exploration == .challenge,words:!compact) { store.exploration = .challenge }
        } else { Tool("Add beam","plus",words:true) { store.add(.beam) } }
    }
}

struct DesignSpacePlot: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let sweep: Sweep
    let baseline: BeamSolution

    var body: some View {
        @Bindable var store = store
        let i = Ink(scheme)
        GeometryReader { geo in
            let compact = geo.size.width < 640
            ScrollView {
                VStack(alignment:.leading,spacing:15) {
                    HStack {
                        VStack(alignment:.leading,spacing:6) {
                            Text("Design space").fontUI(21,.semibold)
                            Text("\(sweep.candidates.count) valid   ·   \(sweep.feasibleCount) feasible   ·   \(sweep.frontier.count) Pareto")
                                .fontUI(12.5,.medium).monospacedDigit().foregroundStyle(i.muted)
                        }
                        Spacer()
                        Toggle("Feasible only",isOn:$store.focusFeasible).toggleStyle(.checkbox).fontUI(12.5)
                            .disabled(sweep.feasibleCount == 0)
                    }
                    ParetoPlot(sweep:sweep).frame(height:max(215,geo.size.height - (compact ? 388 : 365)))
                        .padding(.horizontal,10).padding(.top,9)
                        .background(i.panel,in:RoundedRectangle(cornerRadius:10))
                    let layout = compact ? AnyLayout(VStackLayout(alignment:.leading,spacing:7)) : AnyLayout(HStackLayout(spacing:12))
                    layout {
                        HStack(spacing:12) {
                            dot(i.green,"Pareto")
                            dot(i.accent,"Feasible")
                            if !store.focusFeasible { dot(i.quiet,"Outside limits") }
                            dot(i.orange,"Selected")
                            Spacer(minLength:0)
                        }
                        PointNavigator()
                    }
                    if sweep.feasibleCount == 0 {
                        Hint("No design meets every limit. Widen the ranges or relax a constraint.",warning:true)
                    }
                    if let c = store.candidate {
                        CandidateSummary(option:c,current:baseline,compact:compact)
                    }
                    Hint("Each point is a valid section. The frontier keeps the lightest for each achieved deflection. \(sweep.invalid) invalid geometries were excluded.")
                }.padding(compact ? 14 : 20)
            }
        }
    }

    private func dot(_ color: Color, _ label: String) -> some View {
        HStack(spacing:5) {
            Circle().fill(color).frame(width:8,height:8)
            Text(label).fontUI(11.5,.medium)
        }.accessibilityElement(children:.combine)
    }
}

private struct PointNavigator: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let ids = store.plottedIDs
        if let id = store.candidate?.id, let index = ids.firstIndex(of:id) {
            HStack(spacing:5) {
                Tool("Previous plotted design","chevron.left") { store.choosePlotted(Double(index)) }.disabled(index==0)
                Text("Point").fontUI(12,.medium)
                StudioInput(label:"Plot point number",value:String(index+1),commit:{ raw in
                    store.choosePlotted(parseEntry(raw) ?? .nan)
                })
                    .frame(width:53,height:28).padding(.horizontal,5)
                    .background(Ink(scheme).field,in:RoundedRectangle(cornerRadius:5))
                    .help("Enter a point number in the current filter.")
                Text("of \(ids.count)").fontUI(12).monospacedDigit().fixedSize()
                Tool("Next plotted design","chevron.right") { store.choosePlotted(Double(index+2)) }.disabled(index==ids.count-1)
            }.fixedSize().accessibilityElement(children:.contain).accessibilityLabel("Visible design points")
        }
    }
}

struct ParetoPlot: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let sweep: Sweep

    private func plotBounds(_ values:[Double], fit:Bool) -> ClosedRange<Double> {
        let upper = max(1e-30,values.max() ?? 0)
        let lower = fit ? (values.min() ?? 0) : 0
        let padding = max((upper-lower)*0.065,upper*0.025)
        return max(0,lower-padding)...(upper+padding)
    }

    var body: some View {
        let i = Ink(scheme)
        let feasibleOnly = store.focusFeasible && sweep.feasibleCount>0
        let values = feasibleOnly ? sweep.candidates.filter(\.feasible) : sweep.candidates
        let massRange = plotBounds(values.map(\.mass),fit:feasibleOnly)
        let motionRange = plotBounds(values.map(\.deflection),fit:feasibleOnly)
        let shift = V2(massRange.lowerBound,motionRange.lowerBound)
        let dx = massRange.upperBound - massRange.lowerBound
        let dy = motionRange.upperBound - motionRange.lowerBound
        let chosen = store.candidate
        GeometryReader { geo in
            let width = max(1,geo.size.width-84), height = max(1,geo.size.height-77)
            let origin = V2(62.0,height+31)
            let axes = V2(width/dx,-height/dy)
            Canvas { ctx,size in
                func xy(_ x: Double,_ y: Double) -> V2 { origin + (V2(x,y)-shift)*axes }
                func point(_ c: Candidate) -> V2 { xy(c.mass,c.deflection) }
                func line(_ a: V2, _ b: V2) {
                    var p = Path()
                    p.move(to:a.cg); p.addLine(to:b.cg)
                    ctx.stroke(p,with:.color(i.edge),lineWidth:1)
                }
                func label(_ text: String, _ anchor: UnitPoint, _ x: Double, _ y: Double) {
                    ctx.draw(Text(text).font(.system(size:11,weight:.medium,design:.monospaced)).foregroundColor(i.muted),
                             at:CGPoint(x:x,y:y),anchor:anchor)
                }
                label("Peak |δ| · mm",.leading,6,10)
                label("Mass · g",.trailing,size.width-12,size.height-9)
                for j in 0...5 {
                    let t = Double(j)/5
                    let x = origin.x+t*width, y = origin.y-t*height
                    line(V2(origin.x,y),V2(origin.x+width,y))
                    line(V2(x,origin.y),V2(x,origin.y-height))
                    label(magnitude((shift.y+dy*t)*1e3,places:3),.trailing,origin.x-8,y)
                    label(magnitude((shift.x+dx*t)*1e3,places:1),j==5 ? .trailing : .center,x,origin.y+15)
                }
                var ok = Path(), excluded = Path()
                for c in values {
                    let p = point(c)
                    let r = feasibleOnly ? 2.3 : 1.7
                    let box = CGRect(x:p.x-r,y:p.y-r,width:2*r,height:2*r)
                    if c.feasible { ok.addEllipse(in:box) } else { excluded.addEllipse(in:box) }
                }
                ctx.fill(excluded,with:.color(i.quiet.opacity(0.5)))
                ctx.fill(ok,with:.color(i.accent.opacity(0.82)))
                var path = Path()
                for (j,index) in sweep.frontier.enumerated() {
                    let p = point(sweep.candidates[index])
                    if j==0 { path.move(to:p.cg) } else { path.addLine(to:p.cg) }
                    ctx.fill(Path(ellipseIn:CGRect(x:p.x-3,y:p.y-3,width:6,height:6)),with:.color(i.green))
                }
                ctx.stroke(path,with:.color(i.green),style:StrokeStyle(lineWidth:2,lineJoin:.round))
                if let c = chosen, !feasibleOnly || c.feasible {
                    let p = point(c)
                    let ring = Path(ellipseIn:CGRect(x:p.x-5.5,y:p.y-5.5,width:11,height:11))
                    ctx.fill(ring,with:.color(i.orange))
                    ctx.stroke(ring,with:.color(i.label),lineWidth:2)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:0).onChanged { e in
                let click = V2(e.location.x,e.location.y)
                func distance(_ c: Candidate) -> Double { (origin+(V2(c.mass,c.deflection)-shift)*axes-click).norm }
                store.candidateID = values.min { distance($0)<distance($1) }?.id
            })
            .accessibilityElement().accessibilityLabel("Mass versus deflection").accessibilityAddTraits(.isImage)
            .accessibilityHint("Adjust to move on the Pareto frontier or use the Point field below to visit any visible design.")
            .accessibilityValue("\(values.count) points, \(sweep.frontier.count) Pareto. Selected " + (chosen.map { massLabel($0.mass) + ", " + millimetres($0.deflection) } ?? "none"))
            .accessibilityAdjustableAction { direction in store.frontierStep(direction == .increment ? 1 : -1) }
        }
    }
}

struct CandidateSummary: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var option: Candidate
    var current: BeamSolution
    var compact: Bool

    var body: some View {
        let i = Ink(scheme)
        let proposed = option.beam
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:7) {
                Text(option.feasible ? "Feasible" : "Outside limits").fontUI(12,.semibold)
                    .foregroundStyle(option.feasible ? i.green : i.orange)
                Text(proposed.input.material.name+" · "+proposed.input.size.sectionTitle).fontUI(12,.medium).lineLimit(1)
                Spacer()
                if let frontier = store.currentSweep?.frontier, !frontier.isEmpty {
                    Text("Pareto").fontUI(11.5).foregroundStyle(i.muted)
                    Tool("Previous Pareto design","chevron.left") { store.frontierStep(-1) }.disabled(frontier.first==option.id)
                    Tool("Next Pareto design","chevron.right") { store.frontierStep(1) }.disabled(frontier.last==option.id)
                }
            }
            if !option.feasible { Hint(option.failures.joined(separator:" · "),warning:true) }
            HStack(spacing:15) {
                if !compact { SectionGlyph(size:proposed.input.size).frame(width:91,height:76) }
                Grid(alignment:.leading,horizontalSpacing:compact ? 13 : 23,verticalSpacing:7) {
                    GridRow {
                        Text("Design")
                        Text("Mass")
                        Text("Peak |δ|")
                        Text("Peak |σ|")
                    }.foregroundStyle(i.muted)
                    row("Current",current)
                    row("Selected",proposed).foregroundStyle(i.accent)
                }.fontUI(12.5,.medium).monospacedDigit().frame(maxWidth:.infinity,alignment:.leading)
            }
            HStack {
                Button("Lightest feasible") { store.candidateID = store.currentSweep?.best?.id }.disabled(store.currentSweep?.best == nil)
                Spacer()
                Button("Save option") { store.saveVariant(proposed.input) }
                Button("Apply") { store.applyVariant(proposed.input) }.buttonStyle(.borderedProminent)
                    .disabled(store.selected?.locked != false || proposed.input == current.input)
            }
        }.padding(14).background(i.panel,in:RoundedRectangle(cornerRadius:10))
    }
    private func row(_ name: String,_ b: BeamSolution) -> some View {
        GridRow {
            Text(name)
            Text(massLabel(b.mass))
            Text(magnitude(b.peakDisplacement*1e3,places:3)+" mm")
            Text(magnitude(b.peakStress/1e6)+" MPa")
        }
    }
}

extension Dimensions {
    var sectionTitle: String {
        profile.name + " · " + number(width*1e3) + " × " + number(height*1e3) +
        (profile == .solid ? "" : " × " + number(wall*1e3)) + " mm"
    }
}

struct SectionGlyph: View {
    @Environment(\.colorScheme) private var scheme
    var size: Dimensions
    var body: some View {
        let palette = Ink(scheme)
        Canvas { ctx,bounds in
            let factor = min((bounds.width-10)/size.width,(bounds.height-10)/size.height)
            let centre = bounds.vector/2
            var path = Path()
            let (outer,inner) = size.section.contours
            for contour in [outer,inner] where !contour.isEmpty {
                path.addLines(contour.map { (centre+V2($0.y,-$0.x)*factor).cg })
                path.closeSubpath()
            }
            ctx.fill(path,with:.color(palette.accent.opacity(0.72)),style:FillStyle(eoFill:true))
            ctx.stroke(path,with:.color(palette.accent),lineWidth:1.5)
        }.accessibilityLabel(size.sectionTitle)
    }
}
