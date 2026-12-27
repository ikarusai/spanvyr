import SwiftUI

struct Guide: View {
    enum Topic:String,CaseIterable,Identifiable {
        case bending = "Beam depth", truss = "Truss forces", gantry = "Gantry", evidence = "Evidence", keys = "Controls"
        var id:Self { self }
    }
    @State private var topic = Topic.bending
    @State private var lesson = BeamLesson()
    @State private var showingResults = false
    @State private var load = 100.0
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        VStack(spacing:0) {
            Picker("Lesson",selection:$topic) {
                ForEach(Topic.allCases) { Text($0.rawValue).tag($0) }
            }.labelsHidden().pickerStyle(.segmented).padding(.horizontal,20).padding(.vertical,13)
                .accessibilityLabel("Lesson topic")
            Rule()
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    switch topic {
                    case .bending: bending
                    case .truss: truss
                    case .gantry: gantry
                    case .evidence: evidence
                    case .keys: shortcuts
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).padding(20)
            }.id(topic.rawValue + (showingResults ? " results" : ""))
            if topic == .bending && lesson.prediction != nil {
                Rule()
                HStack {
                    if showingResults {
                        Button("Prediction & curves") { showingResults = false }
                        Spacer()
                        PanelTitle("2 of 2   ·   Compare")
                    } else {
                        PanelTitle("1 of 2   ·   Predict")
                        Spacer()
                        Button("Results & equations") { showingResults = true }
                            .buttonStyle(.borderedProminent)
                    }
                }.padding(.horizontal,20).frame(height:44)
            }
        }.frame(height:525)
    }

    @ViewBuilder private var gantry:some View {
        Text("Will the carriage clear the beam?").fontUI(20,.semibold)
        Hint("A 320 mm crossbeam has a guide on either side. Try the three saved configurations, then find a lighter assembly that meets the same checks.")
        Button("Open adjustable gantry") { store.openExercise(Example.gantry.project(),in:.parameters) }
            .buttonStyle(.borderedProminent)
        Hint("This opens a new example. Save your current work when prompted.")
        Rule()
        Text("1   Inspect the tight fit").fontUI(14,.semibold)
        Hint("In Parameters, running_gap starts at −1 mm. Open Interference and choose Section detail. Each guide overlaps the beam by 1 mm, with a shared volume of 36 × 20 × 1 = 720 mm³.")
        Text("2   Move both guides").fontUI(14,.semibold)
        Hint("Apply Workshop in Parameters. Both guides now have a 1.5 mm gap. Run checks in Verify to see all four results.")
        Text("3   Find the governing load").fontUI(14,.semibold)
        Hint("Select Crossbeam. Open Load cases in Simulation and inspect peak travel. The 40 N centre load has a factor of 1.25. The resulting 50 N bends the beam by about 0.502 mm at midspan.")
        Text("4   Compare designs").fontUI(14,.semibold)
        Hint("Compare configurations in Parameters. Inspect Long span and check which limits it exceeds. From Workshop, sample span from 300 to 340 in five steps in Design study. Apply a passing design or use Undo to return.")
        Hint("The model uses independent, prescribed loads on an ideal beam. It excludes hardware weight, moving contact and manufacturing variation.",warning:true)
    }

    @ViewBuilder private var bending:some View {
        let i = Ink(scheme)
        let answered = lesson.prediction != nil
        if let (base,b) = try? lesson.solve() {
            if showingResults {
                Text("How much mass buys that stiffness?").fontUI(20,.semibold)
            } else {
                Text("Twice as deep. How much bend?").fontUI(21,.semibold)
                Hint("A 240 mm cantilever is 30 mm wide and 12 mm deep. Predict its tip displacement when depth doubles. Keep material, width, span and load fixed.")
                HStack(spacing:9) {
                    ForEach(BeamLesson.Guess.allCases) { guess in
                        Button { lesson.choose(guess) } label: {
                            Text(guess.rawValue).fontUI(13,.medium).frame(maxWidth:.infinity,minHeight:32)
                                .contentShape(Rectangle())
                        }.buttonStyle(QuietStyle(active:lesson.prediction==guess))
                            .background(i.field,in:RoundedRectangle(cornerRadius:6))
                            .accessibilityAddTraits(lesson.prediction==guess ? .isSelected : [])
                    }
                    if answered { Tool("Reset prediction","arrow.counterclockwise") { lesson = BeamLesson() } }
                }
                if let guess = lesson.prediction {
                    Text(guess == .eighth ? "Correct. Twice the depth gives one eighth of the bend." : "At double depth the beam bends one eighth as far.")
                        .fontUI(13.5,.semibold).foregroundStyle(guess == .eighth ? i.green : i.orange)
                }
                LessonCurve(base:base,adjusted:b,showComparison:answered)
            }
            if answered {
                HStack(spacing:25) {
                    StudioCounter(name:"Depth",value:lesson.depth,range:12...24,unit:"mm") { lesson.depth = $0 }
                    StudioCounter(name:"Load",value:Int(lesson.force),range:1...10,unit:"N") { lesson.force = Double($0) }
                }.fontUI(13,.medium)
            }
            if showingResults && answered {
                Grid(alignment:.leading,horizontalSpacing:16,verticalSpacing:8) {
                    GridRow {
                        Text("Beam"); Text("Mass"); Text("Inertia"); Text("Tip bend"); Text("Root stress")
                    }.foregroundStyle(i.muted)
                    lessonLine(base,"Initial")
                    lessonLine(b,"Adjusted").foregroundStyle(i.accent)
                }.fontUI(12.5,.medium).monospacedDigit()
                Rule()
                HStack(spacing:16) {
                    Text("I = b h³ / 12")
                    Spacer(minLength:0)
                    Text("δ = P L³ / (3 E I)")
                    Spacer(minLength:0)
                    Text("m = ρ b h L")
                }.fontUI(14,.medium,mono:true).foregroundStyle(i.accent).lineLimit(1).minimumScaleFactor(0.9)
                    .accessibilityElement(children:.ignore)
                    .accessibilityLabel("Second moment equals width times depth cubed divided by twelve. Deflection equals force times span cubed over three E I. Mass equals density times width times depth times span.")
                Hint("Doubling h raises the second moment of area eightfold. Mass grows only in proportion to h. Try a different depth or load. Both beams use the same nominal 3 GPa modulus.")
                Text("Continue in a new project").fontUI(14,.semibold)
                HStack {
                    Button("View bending") { openDepth(.simulation) }.buttonStyle(.borderedProminent)
                    Button("Compare sections") { openDepth(.optimize) }
                    Button("Enter a reading") { openDepth(.experiment) }
                }
                Hint("A new lesson project opens. Save changes to your current work when prompted.")
            } else if !answered {
                Text("Choose a prediction to compare the two designs.").fontUI(13.5,.medium)
                Hint("These are calculated displacements under a prescribed point load. No physical measurements are used.")
            }
        }
    }

    private func openDepth(_ workspace:Workspace) {
        do { store.openExercise(try lesson.project(),in:workspace) }
        catch { store.error = error.localizedDescription }
    }

    private func lessonLine(_ b:BeamSolution,_ title:String) -> some View {
        GridRow {
            Text(title)
            Text(massLabel(b.mass))
            Text(magnitude(b.section.inertia*1e12)+" mm⁴")
            Text(magnitude(b.tip*1000,places:3)+" mm")
            Text(magnitude(b.peakStress/1e6,places:3)+" MPa")
        }.accessibilityElement(children:.combine)
    }

    private var triangle:Part {
        var p = Part.make(.truss)
        var model = Truss.triangle
        model.nodes[2].load.y = -load
        p.truss = model
        p.name = "Three-bar frame"
        return p
    }
    @ViewBuilder private var truss:some View {
        let i = Ink(scheme)
        let part = triangle
        if let result = try? TrussSolution(part) {
            Text("Why does the bottom bar stretch?").fontUI(21,.semibold)
            Hint("The top joint pushes the two inclined members outward. The lower tie pulls the supports together. In this pin-and-roller model, both supports carry half the vertical load.")
            StudioCounter(name:"Downward force",value:Int(load),range:0...200,unit:"N",step:10) { load = Double($0) }
            HStack(spacing:22) {
                TriangleDiagram(solution:result).frame(width:246,height:155)
                VStack(spacing:9) {
                    KeyValue("Left reaction",magnitude(result.reactions[0].y)+" N")
                    KeyValue("Right reaction",magnitude(result.reactions[1].y)+" N")
                    KeyValue("Tie",displaySigned(result.members[0].force)+" N")
                    KeyValue("Left diagonal",displaySigned(result.members[1].force)+" N")
                    KeyValue("Right diagonal",displaySigned(result.members[2].force)+" N")
                }
            }
            Text("N = E A ΔL / L        σ = N / A").fontUI(14,.medium,mono:true).foregroundStyle(i.accent)
            Hint("A positive axial force means tension. Negative means compression. Slender compressed bars may buckle before the material’s assumed stress limit. The axial model omits buckling.")
            Button("Open this truss in Simulation") {
                let example = Project(title:"Truss forces",parts:[part],note:"Three axial rods with ideal pin and roller supports.")
                store.openExercise(example,in:.simulation)
            }.buttonStyle(.borderedProminent)
        }
    }

    private var evidence:some View {
        let i = Ink(scheme)
        return VStack(alignment:.leading,spacing:12) {
            Text("How close is a prediction?").fontUI(21,.semibold)
            Hint("The EPQ-sized analytical example is 100 × 20 × 11 mm. With E = 2.50 GPa and a 10 N virtual tip load, the model predicts 0.601052 mm of displacement and 2.479339 MPa at the root.")
            Hint("Its span-to-depth ratio is 9.09. Shear flexibility and clamp compliance can matter. This is a reference calculation, with no measurements.",warning:true)
            PanelTitle("Use your own evidence")
            Hint("1. Match the clear span, width, depth, material and loading to the specimen. In Experiment, set the gauge station as a percentage of the clear span.")
            Hint("2. Use the same sign for the unloaded zero and loaded dial reading. Apply the gain and give an absolute uncertainty in calibrated millimetres.")
            Text("δobs = (raw − zero) × gain").fontUI(14,.medium,mono:true).foregroundStyle(i.accent)
            Hint("3. Compare each signed residual to its bound. A discrepancy can reflect either the model or the measurement method. Agreement does not validate every assumption.")
            Text("Error % = 100 × |δobs − δmodel| / |δmodel|").fontUI(14,.medium,mono:true).foregroundStyle(i.accent)
            Hint("Percentage error is undefined at zero prediction. Simulated examples stay separate from manual readings.")
            Button("Open EPQ example in Experiment") { store.openExercise(Example.coupon.project(),in:.experiment) }
                .buttonStyle(.borderedProminent)
        }
    }

    private var shortcuts:some View {
        VStack(alignment:.leading,spacing:11) {
            PanelTitle("Viewport")
            KeyValue("Orbit","Drag or arrows")
            KeyValue("Pan","Shift-drag or Shift + arrows")
            KeyValue("Zoom","Scroll, pinch or + / −")
            KeyValue("Frame all / selected","F / Shift-F")
            KeyValue("Front, right, top, isometric","1, 3, 7, 0")
            KeyValue("Toggle perspective","P")
            KeyValue("Measure a reference point","⇧⌘L")
            KeyValue("Save a camera view","⇧⌘B")
            KeyValue("Isolate selection","⌥⌘I")
            KeyValue("Previous / next component","⌘[ / ⌘]")
            Hint("Press ⌥⌘V or click the viewport to focus its keys. Camera controls offer named views. X follows the beam, Y is up and Z spans the width.")
            Hint("Seen end-on, a force uses a cross to point into the screen and a dot to point towards you. A positive beam moment is clockwise in Front view.")
            PanelTitle("Studio")
            KeyValue("Command palette","⌘K")
            KeyValue("Workspaces in toolbar order","⌘1 through ⌘5")
            KeyValue("Parameters","⌘9")
            KeyValue("Load cases","⌥⌘L")
            KeyValue("Interference","⌥⌘R")
            KeyValue("Design study","⌥⌘Y")
            KeyValue("Components / inspector / results","⌥⌘1 / 2 / 3")
            KeyValue("Undo / redo","⌘Z / ⇧⌘Z")
            KeyValue("Preview engineering report","⌘P")
            KeyValue("Save / save a copy","⌘S / ⇧⌘S")
            Hint("Use Return to commit a number, Escape to cancel. Settings changes text scale, appearance and panel sizes.")
            Hint("In millimetre fields, enter a length such as 5 cm or 1/4 in. Project formulas use bare numbers in mm.")
            Hint("The educational model cannot establish safe loads or replace verification of a physical design.",warning:true)
        }
    }
}

private struct LessonCurve:View {
    @Environment(\.colorScheme) private var scheme
    let base,adjusted:BeamSolution
    let showComparison:Bool
    var body:some View {
        let i = Ink(scheme)
        let original = "12 mm  ·  "+magnitude(base.tip*1e3,places:3)+" mm down"
        let updated = millimetres(adjusted.input.size.height)+"  ·  "+magnitude(adjusted.tip*1e3,places:3)+" mm down"
        return VStack(alignment:.leading,spacing:7) {
            HStack {
                Text(original).foregroundStyle(i.orange)
                Spacer()
                if showComparison { Text(updated).foregroundStyle(i.accent) }
            }.fontUI(12.5,.semibold)
            Canvas { ctx,size in
                let width = size.width-25, height = size.height-18
                let factor = height/base.tip
                let start = V2(9,8)
                func draw(_ points:[V2],_ color:Color,_ weight:Double,_ dash:[CGFloat] = []) {
                    var line = Path()
                    line.addLines(points.map(\.cg))
                    ctx.stroke(line,with:.color(color),style:StrokeStyle(lineWidth:weight,lineCap:.round,dash:dash))
                }
                for j in 0...4 {
                    let x = start.x+width*Double(j)/4
                    draw([V2(x,start.y),V2(x,height+8)],i.edge,1)
                }
                draw([start,start+V2(width,0)],i.muted,1.2,[5,5])
                draw([V2(9,1),V2(9,23)],i.muted,4)
                func curve(_ b:BeamSolution,_ color:Color,_ dash:[CGFloat]) {
                    let points = b.samples(55).map { start+V2(width*$0.x/b.span,factor*$0.displacement) }
                    draw(points,color,2.8,dash)
                    let tip = start+V2(width,factor*b.tip)
                    ctx.fill(Path(ellipseIn:CGRect(x:tip.x-4.5,y:tip.y-4.5,width:9,height:9)),with:.color(color))
                }
                curve(base,i.orange,showComparison ? [6,4] : [])
                if showComparison { curve(adjusted,i.accent,[]) }
            }.frame(height:90)
            Hint("Clamp to tip  ·  "+loadLabel(base.load.force)+" N  ·  Vertical scale exaggerated" + (showComparison ? " equally for both curves" : ""))
        }.padding(12).background(i.base,in:RoundedRectangle(cornerRadius:10))
            .accessibilityElement(children:.ignore).accessibilityAddTraits(.isImage)
            .accessibilityLabel("Displacement curves, increased vertical scale")
            .accessibilityValue(original+(showComparison ? ", "+updated : ""))
    }
}

private struct TriangleDiagram:View {
    @Environment(\.colorScheme) private var scheme
    let solution:TrussSolution
    var body:some View {
        let i = Ink(scheme)
        let diagonal = solution.members[1].force
        return Canvas { ctx,size in
            let center = V2(size.width/2,size.height-22)
            let factor = min((size.width-30)/0.2,(size.height-60)/0.1)
            let pts = solution.truss.nodes.map { center + $0.point*V2(factor,-factor) }
            func line(_ a:V2,_ b:V2,_ tint:Color,_ width:Double) {
                var path = Path()
                path.addLines([a.cg,b.cg])
                ctx.stroke(path,with:.color(tint),lineWidth:width)
            }
            for (k,bar) in solution.truss.bars.enumerated() {
                let n = solution.members[k].force
                line(pts[bar.a],pts[bar.b],n==0 ? i.quiet : n>0 ? i.accent : i.orange,4)
            }
            for p in pts { ctx.fill(Path(ellipseIn:CGRect(x:p.x-4,y:p.y-4,width:8,height:8)),with:.color(i.label)) }
            if diagonal != 0 {
                let tip = pts[2]-V2(0,8)
                line(tip,tip-V2(0,24),i.label,2)
                for sign in [-1.0,1.0] { line(tip,tip-V2(4*sign,8),i.label,2) }
            }
            for k in 0...1 {
                let label = Text(k==0 ? "Pin" : "Roller").font(.system(size:12,weight:.medium)).foregroundColor(i.muted)
                ctx.draw(label,at:(pts[k]+V2(0,14)).cg)
            }
        }.accessibilityElement(children:.ignore).accessibilityAddTraits(.isImage)
            .accessibilityLabel("Three members with a central load at the top, a left pin and a right vertical restraint")
            .accessibilityValue("Tie " + displaySigned(solution.members[0].force) + " newtons, left diagonal " + displaySigned(solution.members[1].force) + " newtons, right diagonal " + displaySigned(solution.members[2].force) + " newtons.")
    }
}
