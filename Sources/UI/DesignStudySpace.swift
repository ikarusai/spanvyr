import SwiftUI

private func outcomeColor(_ name:String,_ ink:Ink) -> Color {
    name == "PASS" ? ink.green : (name == "FAIL" ? ink.red : ink.orange)
}

struct DesignStudySpace:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let lab = store.lab, i = Ink(scheme)
        GeometryReader { area in
            let small = area.size.width < 620 || store.textScale > 1.1
            ScrollView {
                VStack(alignment:.leading,spacing:15) {
                    HStack(spacing:8) {
                        Text("Design study").fontUI(20,.semibold)
                        Spacer(minLength:5)
                        if lab.result != nil {
                            Menu("Export") {
                                Button("Design study · PDF…") { store.saveStudy("pdf") }
                                Button("Inputs and results · JSON…") { store.saveStudy("json") }
                                Button("All samples · CSV…") { store.saveStudy("csv") }
                            }.fixedSize()
                        }
                    }
                    if let study = lab.result {
                        StudyStats(study:study)
                        DesignDistribution(study:study,compact:small)
                        DesignTable(study:study,compact:small)
                        Hint(study.scope)
                    } else if lab.running {
                        ProgressView(value:Double(lab.completed),total:Double(max(1,lab.total))) {
                            Text("Regenerating \(lab.completed) of \(lab.total) designs…").fontUI(13)
                        }
                        Button("Stop study") { lab.clear() }
                    } else {
                        StudyPlanPreview()
                    }
                }.padding(small ? 14 : 20)
            }
        }.background(i.panel)
    }
}

private struct StudyPlanPreview:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let lab = store.lab, i = Ink(scheme), book = store.book
        let count = store.project.requirements?.count ?? 0
        if let problem = lab.problem { Hint(problem,warning:true) }
        if book.variables.isEmpty {
            Hint("Name a numeric input and link it to a component. Then sweep a range or compare saved configurations against the current requirements.")
            Button("Open Parameters") { store.workspace = .parameters }
            Button("Open adjustable gantry") { store.newProject(.gantry) }
        } else {
            Text(lab.plan.parameter == nil ? "Compare saved configurations" : "Sweep a project input").fontUI(15,.semibold)
            Hint("Each sample regenerates a separate design. Review every check before applying one result to the project.")
            VStack(alignment:.leading,spacing:11) {
                KeyValue("Current assembly",massLabel(store.scene.mass))
                KeyValue("Requirements",String(count))
                KeyValue("Check fit",lab.plan.minimum_mm.map { "Minimum "+entryLabel($0)+" mm" } ?? "Off")
                if let parameter = lab.plan.parameter {
                    KeyValue(parameter,entryLabel(lab.plan.lower)+" … "+entryLabel(lab.plan.upper))
                    KeyValue("Samples",String(lab.plan.samples))
                } else {
                    ForEach(book.presets) { item in
                        Rule()
                        Text(item.name).fontUI(13,.semibold)
                        Text(item.inputs.keys.sorted().map { $0+" = "+entryLabel(item.inputs[$0] ?? 0) }.joined(separator:"   "))
                            .fontUI(12,mono:true).foregroundStyle(i.muted)
                    }
                }
            }.padding(14).background(i.base,in:RoundedRectangle(cornerRadius:7))
            if count == 0 {
                Hint("Add requirements in Verify to qualify designs. Without requirements, samples remain unsupported.",warning:true)
            }
            Tool("Evaluate designs","play.fill",words:true,primary:true) { lab.run(store.project,store.scene) }
        }
    }
}

private struct StudyStats:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let study:DesignStudy
    var body:some View {
        let i = Ink(scheme)
        HStack(spacing:0) {
            stat("Passing","\(study.passing) / \(study.points.count)",study.passing == 0 ? i.orange : i.green)
            Rule(vertical:true).frame(height:38)
            stat("Lightest pass",study.best?.input.label ?? "None",i.label)
            Rule(vertical:true).frame(height:38)
            stat("Mass",study.best?.mass_g.map { massLabel($0/1000) } ?? "—",i.label)
        }.background(i.base,in:RoundedRectangle(cornerRadius:7))
    }
    private func stat(_ title:String,_ value:String,_ tint:Color) -> some View {
        VStack(alignment:.leading,spacing:7) {
            PanelTitle(title)
            Text(value).fontUI(16,.semibold).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.69).help(value)
        }.padding(11).frame(maxWidth:.infinity,alignment:.leading)
    }
}

private struct DesignDistribution:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.studioScale) private var scale
    let study:DesignStudy
    let compact:Bool
    private var metric:Requirement? { study.source.requirements?.first { $0.id == store.lab.metric } }
    private func yValue(_ point:DesignPoint) -> Double? {
        if let metric { return point.checks.first(where:{ $0.id == metric.id })?.actual }
        return point.mass_g
    }
    var body:some View {
        @Bindable var lab = store.lab
        let i = Ink(scheme), count = study.points.count, labelSize = 10.7*scale
        let left = 67*scale, right = 40*scale
        let selected = lab.selected
        let values = study.points.map(yValue)
        let cutoff = metric.map { $0.expected }
        let limits = [cutoff,values.compactMap { $0 }.min(),values.compactMap { $0 }.max()].compactMap { $0 }
        let top = limits.max() ?? 1, bottom = limits.min() ?? 0
        let padding = max((top-bottom)*0.15,max(abs(top)*0.015,1e-9))
        let low = bottom-padding, span = top-bottom+2*padding
        let unit = metric?.metric.unit ?? "g"
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:8) {
                Text(study.plan.parameter ?? "Configuration").fontUI(13,.semibold).lineLimit(1)
                Spacer(minLength:4)
                Picker("Plot quantity",selection:$lab.metric) {
                    Text("Assembly mass").tag(nil as String?)
                    ForEach(study.source.requirements ?? [],id:\.id) { test in Text(test.id).tag(Optional(test.id)) }
                }.labelsHidden().frame(maxWidth:compact ? 155 : 220)
                Text(unit).fontUI(12).foregroundStyle(i.muted)
            }
            GeometryReader { area in
                Canvas { ctx,size in
                    let w = max(1,size.width-left-right), h = max(1,size.height-45)
                    func x(_ n:Int) -> Double { left+w*(count==1 ? 0.5 : Double(n)/Double(count-1)) }
                    func y(_ n:Double) -> Double { 13+h*(1-(n-low)/span) }
                    func caption(_ text:String) -> Text {
                        Text(text).font(.system(size:labelSize,design:.monospaced)).foregroundStyle(i.muted)
                    }
                    for tick in 0...4 {
                        let n = low+span*Double(tick)/4
                        var line = Path()
                        line.move(to:CGPoint(x:left,y:y(n)))
                        line.addLine(to:CGPoint(x:size.width-right,y:y(n)))
                        ctx.stroke(line,with:.color(i.edge),lineWidth:1)
                        ctx.draw(caption(String(format:"%.4g",n)),at:CGPoint(x:left-7,y:y(n)),anchor:.trailing)
                    }
                    if let cutoff {
                        var target = Path()
                        target.move(to:CGPoint(x:left,y:y(cutoff)))
                        target.addLine(to:CGPoint(x:size.width-right,y:y(cutoff)))
                        ctx.stroke(target,with:.color(i.orange),style:StrokeStyle(lineWidth:1.4,dash:[5,3]))
                    }
                    let longest = study.points.map { min(10,$0.input.label.count) }.max() ?? 1
                    let slot = Double(longest)*labelSize*0.64+16
                    let intervals = max(1,min(count-1,Int(w/slot)))
                    let ticks = Set((0...intervals).map { Int((Double(count-1)*Double($0)/Double(intervals)).rounded()) })
                    for row in study.points {
                        let center = x(row.id)
                        if ticks.contains(row.id) {
                            let raw = row.input.label
                            let label = raw.count > 10 ? String(raw.prefix(9))+"…" : raw
                            ctx.draw(caption(label),at:CGPoint(x:center,y:h+30))
                        }
                        guard let value = values[row.id] else { continue }
                        let py = y(value)
                        let color = outcomeColor(row.status,i)
                        let rect = CGRect(x:center-4.5,y:py-4.5,width:9,height:9)
                        let mark = row.status == "PASS" ? Path(ellipseIn:rect) : Path(rect)
                        ctx.fill(mark,with:.color(color))
                        if selected == row.id {
                            ctx.stroke(Path(ellipseIn:rect.insetBy(dx:-4,dy:-4)),with:.color(i.accent),lineWidth:1.7)
                        }
                    }
                }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0).onChanged { p in
                    let t = ((p.location.x-left)/max(1,area.size.width-left-right)).clamped(0,1)
                    lab.selected = Int((t*Double(count-1)).rounded())
                    lab.passingOnly = false
                }).accessibilityLabel("Select design sample").accessibilityValue(lab.active?.input.label ?? "None")
                    .accessibilityAdjustableAction { direction in
                        lab.passingOnly = false
                        lab.selected = max(0,min(count-1,(lab.selected ?? 0)+(direction == .increment ? 1 : -1)))
                    }
            }.frame(height:compact ? 182 : 212)
            if let active = lab.active {
                HStack(spacing:6) {
                    Text(active.input.label).fontUI(12,.semibold).lineLimit(1)
                    Text(yValue(active).map { magnitude($0,places:5)+" "+unit } ?? "Unavailable").fontUI(12,mono:true)
                    Spacer(minLength:2)
                    if let test = metric {
                        Text("Target "+test.metric.relation+" "+entryLabel(test.expected)+" "+unit)
                            .fontUI(11.5,.medium).lineLimit(1).minimumScaleFactor(0.65).foregroundStyle(i.orange)
                    }
                }
            }
            if cutoff != nil { Hint("Points show overall results. The target line uses the nominal limit before tolerance.") }
        }
    }
}

private struct DesignTable:View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let study:DesignStudy
    let compact:Bool
    var body:some View {
        let i = Ink(scheme), lab = store.lab
        VStack(alignment:.leading,spacing:0) {
            HStack {
                PanelTitle("Samples")
                Spacer()
                Tool("Passing only","line.3.horizontal.decrease.circle",active:lab.passingOnly,words:true) {
                    lab.passingOnly.toggle()
                    if lab.passingOnly && lab.active?.status != "PASS" { lab.selected = study.bestIndex }
                }.disabled(study.passing == 0)
            }
            HStack(spacing:6) {
                Text("Input").frame(maxWidth:.infinity,alignment:.leading)
                Text("Result").frame(width:compact ? 85 : 106,alignment:.leading)
                Text("Checks").frame(width:66,alignment:.trailing)
                if !compact { Text("Fit").frame(width:106,alignment:.trailing) }
                Text("Mass").frame(width:86,alignment:.trailing)
            }.fontUI(11.5,.medium).foregroundStyle(i.muted).padding(.horizontal,9).frame(height:27)
            ForEach(study.points.filter { !lab.passingOnly || $0.status == "PASS" }) { row in
                Rule()
                sample(row)
            }
        }
    }

    private func sample(_ row:DesignPoint) -> some View {
        let i = Ink(scheme), lab = store.lab
        let checkCount = "\(row.passed)/\(study.baselineChecks.count)"
        return Button { lab.selected = row.id; store.showInspector = true } label: {
            HStack(spacing:6) {
                Text(row.input.label).fontUI(13,.medium).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)
                Text(row.status).fontUI(11.5,.semibold).foregroundStyle(outcomeColor(row.status,i))
                    .lineLimit(1).minimumScaleFactor(0.65).frame(width:compact ? 85 : 106,alignment:.leading)
                Text(checkCount).fontUI(12,mono:true).frame(width:66,alignment:.trailing)
                if !compact {
                    Text(row.inspection?.status ?? "—").fontUI(11.5,.semibold)
                        .foregroundStyle(row.inspection.map { outcomeColor($0.status,i) } ?? i.muted)
                        .frame(width:106,alignment:.trailing)
                }
                Text(row.mass_g.map { massLabel($0/1000) } ?? "—").fontUI(12,mono:true)
                    .lineLimit(1).minimumScaleFactor(0.65).frame(width:86,alignment:.trailing)
            }.padding(.horizontal,9).frame(height:35).background(lab.selected == row.id ? i.selected : Color.clear)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(row.summary).accessibilityLabel("Inspect sample "+row.input.label)
            .accessibilityValue(row.status+" · "+row.summary).accessibilityAddTraits(lab.selected == row.id ? .isSelected : [])
    }
}
