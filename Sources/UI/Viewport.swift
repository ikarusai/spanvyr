import SwiftUI
import simd

struct Viewport: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let i = Ink(scheme), model = store.displayed
        GeometryReader { geo in
            let size = geo.size.vector
            let small = size.x < 520
            ZStack {
                Surface(store: store, scene: model, selection: store.workspace == .contacts ? nil : store.selection, camera: store.camera, config: store.display, dark: i.dark,focusID:store.viewportFocus)
                MeasureOverlay(scene: model, camera: store.camera, id: store.selection, showDimensions: store.display.dimensions,
                               points: store.measures, dark: i.dark)
                    .allowsHitTesting(false).accessibilityHidden(true)
                if let slice = store.slice { SectionOverlay(slice:slice,camera:store.camera) }
                if store.studying { StudyOverlay() }
                if model.visible.isEmpty {
                    EmptyPanel(icon: "cube.transparent", title: model.bodies.isEmpty ? "Start a design" : "Nothing visible",
                               text: model.bodies.isEmpty ? "Add a component to begin." : "Use the eye beside a component to show it.")
                        .allowsHitTesting(false)
                }
                VStack(spacing: 8) {
                    HStack(alignment: .top) {
                        ViewMenu(compact: small,size:size)
                        if store.isolation != nil {
                            Tool("Exit isolation","scope",active:true,words:!small) { store.toggleIsolation() }.modifier(FloatingBar())
                        }
                        Spacer()
                        OrientationWidget(camera: store.camera, dark: i.dark)
                    }
                    Spacer()
                    if store.pointer == .measure {
                        HStack {
                            Image(systemName: "ruler")
                            Text(store.distance.map { "Distance  " + millimetres($0,places: 4) } ??
                                 (store.measures.isEmpty ? "Pick a surface" : "Pick the second point"))
                                .fontUI(12.5,.medium)
                            Button("Set point…") { store.selectLandmark() }.disabled(model.visible.isEmpty)
                                .accessibilityLabel("Measure by reference point")
                            Tool("Clear measurement","xmark") { store.measures = [] }
                        }.padding(.leading,10).modifier(FloatingBar())
                    }
                    HStack(alignment: .bottom) {
                        if !small {
                            if !store.studying { ScaleKey(lens: store.camera.lens(size)) }
                            Spacer(minLength: 6)
                        }
                        HStack(spacing: 0) {
                            Tool("Frame all", "viewfinder", help: "Frame all · F") { store.fit() }
                            Tool("Zoom out", "minus.magnifyingglass") { store.camera.magnify(1/1.22,at:size/2,size:size) }
                            Tool("Zoom in", "plus.magnifyingglass") { store.camera.magnify(1.22,at:size/2,size:size) }
                            if store.canIsolate && store.isolation == nil {
                                Tool("Isolate selection","scope",help:"Isolate selection · ⌥⌘I") { store.toggleIsolation() }
                            }
                            Rule(vertical: true).frame(height: 15).padding(.horizontal,4)
                            Tool("Grid", "grid", active: store.display.grid) { store.display.grid.toggle() }
                            Tool("Dimensions", "arrow.left.and.right", active: store.display.dimensions) { store.display.dimensions.toggle() }
                            RenderMenu()
                        }.padding(3).modifier(FloatingBar())
                    }
                }.padding(small ? 10 : 15)
            }.clipped()
        }
        .background(i.base)
    }
}

struct FloatingBar: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.background(Ink(scheme).panel.opacity(0.975), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(Ink(scheme).edge,lineWidth: 1))
            .shadow(color: .black.opacity(0.09), radius: 4, y: 1)
    }
}

struct ViewMenu: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var compact: Bool
    let size:V2
    var body: some View {
        Menu {
            Button("Focus viewport") { store.viewportFocus = UUID() }
            Button(store.camera.perspective ? "Use orthographic" : "Use perspective") { store.camera.perspective.toggle() }
            Button("Frame all") { store.fit() }
            Button("Frame selected") { store.fit(onlySelection: true) }.disabled(store.selected == nil)
            Divider()
            Button("Save camera view…") { store.sheet = .view }
            if !store.savedViews.isEmpty {
                Menu("Saved views") {
                    ForEach(store.savedViews) { view in
                        Button(view.name) { store.restoreView(view) }
                    }
                    Divider()
                    Menu("Replace with current camera") {
                        ForEach(store.savedViews) { view in Button(view.name) { store.saveView(view.name,replacing:true) } }
                    }
                    Menu("Remove") {
                        ForEach(store.savedViews) { view in Button(view.name) { store.deleteView(view.name) } }
                    }
                }
            }
            Button("Export rendered PNG…") {
                store.saveArtifact("Rendered view","png") { try store.viewportPNG(size:size,dark:scheme == .dark) }
            }.disabled(store.displayed.visible.isEmpty)
            Divider()
            ForEach(ViewAngle.allCases) { v in Button(v.rawValue) { store.preset(v) } }
            Divider()
            Button("Orbit left") { store.camera.orbit(V2(-25,0)) }
            Button("Orbit right") { store.camera.orbit(V2(25,0)) }
            Button("Orbit up") { store.camera.orbit(V2(0,25)) }
            Button("Orbit down") { store.camera.orbit(V2(0,-25)) }
            Menu("Pan scene") {
                Button("Left") { store.camera.pan(V2(-30,0),size:size) }
                Button("Right") { store.camera.pan(V2(30,0),size:size) }
                Button("Up") { store.camera.pan(V2(0,-30),size:size) }
                Button("Down") { store.camera.pan(V2(0,30),size:size) }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "view.3d").fontUI(14)
                Text(store.camera.perspective ? (compact ? "Persp" : "Perspective") : (compact ? "Ortho" : "Orthographic"))
                    .fontUI(12,.medium)
                Image(systemName: "chevron.down").fontUI(9,.bold)
            }.padding(.horizontal, 10).frame(height: 31).modifier(FloatingBar())
        }.lowKeyMenu().accessibilityLabel("Camera and projection").accessibilityValue(store.camera.perspective ? "Perspective" : "Orthographic")
    }
}

struct RenderMenu: View {
    @Environment(StudioStore.self) private var store
    var body: some View {
        @Bindable var store = store
        Menu {
            Picker("Display",selection: $store.display.mode) {
                ForEach(RenderMode.allCases) { mode in Label(mode.rawValue,systemImage: mode.icon).tag(mode) }
            }.pickerStyle(.inline)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: store.display.mode.icon).fontUI(14)
                Image(systemName: "chevron.down").fontUI(9,.bold)
            }.frame(width: 41,height: 30)
        }.lowKeyMenu().accessibilityLabel("Display style").accessibilityValue(store.display.mode.rawValue).help("Solid, edges, mesh or wireframe")
    }
}

struct OrientationWidget: View {
    @Environment(StudioStore.self) private var store
    let camera: Camera
    let dark: Bool
    private func xy(_ a: Axis) -> V2 {
        V2(simd_dot(camera.right, a.unit),-simd_dot(camera.up, a.unit))*32
    }
    private func ink(_ axis: Axis) -> Color {
        [Color(hex: 0xF4777E),Color(hex: 0x64D3A4),Color(hex: 0x68AEFF)][axis.index]
    }
    var body: some View {
        ZStack {
            Canvas { ctx,size in
                let middle = size.vector/2
                for a in Axis.allCases {
                    var axis = Path()
                    axis.move(to: middle.cg)
                    axis.addLine(to: (middle+xy(a)).cg)
                    ctx.stroke(axis,with: .color(ink(a)),lineWidth: 2)
                    var neg = Path()
                    neg.move(to: middle.cg)
                    neg.addLine(to: (middle-xy(a)*0.65).cg)
                    ctx.stroke(neg, with: .color(ink(a).opacity(0.55)),lineWidth: 1.5)
                }
            }.allowsHitTesting(false)
            ForEach(Axis.allCases) { a in
                let name = [ViewAngle.right,.top,.front][a.index]
                Button { store.preset(name) } label: {
                    Text(a.rawValue).font(.system(size: 10.5,weight: .bold))
                        .foregroundStyle(Color(hex: 0x12243A))
                        .frame(width: 18,height: 18).background(ink(a),in: Circle())
                        .overlay(Circle().stroke((dark ? Color.white : Color.black).opacity(0.16)))
                        .frame(width: 25,height: 25).contentShape(Circle())
                }
                .buttonStyle(.plain).offset(x: xy(a).x,y: xy(a).y)
                .help(name.rawValue + " view").accessibilityLabel(name.rawValue + " view along " + a.rawValue)
            }
        }.frame(width: 85,height: 85)
    }
}

struct ScaleKey: View {
    @Environment(\.colorScheme) private var scheme
    var lens: Lens
    var body: some View {
        let width = lens.scale * lens.step
        VStack(alignment: .leading,spacing: 4) {
            Text(millimetres(lens.step,places: 4) + (lens.camera.perspective ? " at focus" : "")).fontUI(11,.medium,mono: true)
            Path { p in
                p.move(to: CGPoint(x: 0,y: 0)); p.addLine(to: CGPoint(x: 0,y: 6))
                p.addLine(to: CGPoint(x: width,y: 6)); p.addLine(to: CGPoint(x: width,y: 0))
            }.stroke(lineWidth: 1.3).frame(width: width,height: 7)
        }.padding(.bottom,4).foregroundStyle(Ink(scheme).muted).accessibilityElement(children: .combine)
    }
}

struct MeasureOverlay: View {
    let scene: Scene
    let camera: Camera
    let id: UUID?
    let showDimensions: Bool
    let points: [V3]
    let dark: Bool
    var body: some View {
        Canvas { ctx, size in
            let lens = camera.lens(size.vector)
            let color = Color(hex: dark ? 0xA5D6FF : 0x175FB7)
            func line(_ a: V2, _ b: V2, _ width: Double = 1, dashed: Bool = false) {
                var path = Path()
                path.move(to: a.cg)
                path.addLine(to: b.cg)
                ctx.stroke(path, with: .color(color),style: StrokeStyle(lineWidth: width,dash: dashed ? [4,3] : []))
            }
            if showDimensions && points.isEmpty, let b = scene.body(id), !b.part.hidden {
                let bounds = b.geometry.mesh.bounds
                let a = lens.project(b.frame.point(V3(bounds.low.x,bounds.high.y,bounds.low.z)))
                let z = lens.project(b.frame.point(V3(bounds.high.x,bounds.high.y,bounds.low.z)))
                let span = (z-a).norm
                if span > 100 {
                    let dir = (z-a)/span
                    let normal = V2(dir.y,-dir.x) * (dir.x > 0 ? 1.0 : -1.0)
                    let length = min(36.0,span*0.12)
                    let start = a + normal*length, end = z + normal*length
                    let mid = (start + end)*0.5
                    if mid.x > 42 && mid.y > 19 && mid.x < size.width-42 && mid.y < size.height-24 {
                        for q in [a,z] {
                            line(q + normal*3,q + normal*(length+6),0.8,dashed: true)
                            let v = q + normal*length
                            line(v - (dir+normal)*3, v + (dir+normal)*3,1.5)
                        }
                        line(start,end)
                        let label = Text(millimetres(bounds.span.x,places:3)).font(.system(size: 11.5,weight:.semibold,design:.monospaced)).foregroundColor(color)
                        let resolved = ctx.resolve(label)
                        let w = resolved.measure(in: size).width+16
                        let rect = CGRect(x: mid.x-w/2,y: mid.y-11,width:w,height:22)
                        let shape = Path(roundedRect:rect,cornerRadius:5)
                        ctx.fill(shape,with:.color(Color(hex:dark ? 0x182635 : 0xF4F8FF)))
                        ctx.stroke(shape,with:.color(color.opacity(0.6)),lineWidth:0.7)
                        ctx.draw(resolved,at:mid.cg)
                    }
                }
            }
            let pixels = points.map(lens.project)
            if pixels.count == 2 { line(pixels[0],pixels[1],1.8) }
            for p in pixels {
                ctx.fill(Path(ellipseIn: CGRect(x: p.x-4,y:p.y-4,width:8,height:8)),with:.color(color))
            }
        }
    }
}
