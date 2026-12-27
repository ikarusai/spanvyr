import SwiftUI

struct StudioModal: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let sheet: StudioSheet
    @State private var name = ""
    var body: some View {
        let i = Ink(scheme)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).fontUI(17,.semibold)
                Spacer()
                Tool("Close","xmark") { store.sheet = nil }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal,18).padding(.vertical,10)
            Rule()
            switch sheet {
            case .proposal: ProposalReview()
            case .revisions: RevisionPanel()
            case .landmark: LandmarkEditor()
            case .elements: ElementStudy()
            case .commands: CommandPalette()
            case .view:
                VStack(alignment:.leading,spacing:14) {
                    Hint("Save the angle, position, zoom and projection in this project. Visibility and section settings stay independent.")
                    HStack {
                        TextField("View name",text:$name).textFieldStyle(.roundedBorder)
                        Button("Save view") {
                            if store.saveView(name) { store.sheet = nil }
                        }.keyboardShortcut(.defaultAction)
                    }
                }.padding(20).onAppear { name = store.nextViewName }
            case .feature:
                if let target = store.featureTarget {
                    FeatureDialog(part:target,existing:store.featureEditing,profile:store.editingForm)
                }
            case .sketch: SketchEditor(part: store.project.part(store.sketchTarget))
            case .rename:
                HStack {
                    TextField("Project name", text: $name).textFieldStyle(.roundedBorder)
                    Button("Rename") {
                        if store.transact("Rename project", { $0.project.title = name.trimmingCharacters(in:.whitespacesAndNewlines) }) {
                            store.sheet = nil
                        }
                    }.keyboardShortcut(.defaultAction)
                }.padding(20).onAppear { name = store.project.title }
            case .settings: WorkspaceSettings()
            case .learn: Guide()
            }
        }
        .frame(width: sheet == .sketch || sheet == .revisions ? 890 : (sheet == .learn ? 650 : 530))
        .background(i.panel).foregroundStyle(i.label)
        .alert("Check your inputs",isPresented: Binding(get:{ store.error != nil },set:{ if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: { Text(store.error ?? "") }
    }
    var title: String {
        switch sheet {
        case .proposal: "Review proposal"
        case .revisions: "Git & revisions"
        case .landmark: "Measure by reference point"
        case .elements: "1D beam finite elements"
        case .commands: "Command palette"
        case .view: "Save camera view"
        case .sketch: "Profile sketch · XY"
        case .feature: store.editingForm ? "Profile operation" : "Solid feature"
        case .rename: "Rename project"
        case .settings: "Workspace settings"
        case .learn: "Studio lessons"
        }
    }
}

struct WorkspaceSettings: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(StudioStore.self) private var store
    var body: some View {
        @Bindable var store = store
        VStack(alignment:.leading,spacing:13) {
            Picker("Appearance",selection: $store.theme) {
                ForEach(StudioTheme.allCases) { mode in Text(mode.rawValue).tag(mode) }
            }.pickerStyle(.segmented)
            Picker("Text size",selection: $store.textScale) {
                Text("Default").tag(1.0)
                Text("Larger").tag(1.15)
                Text("Large").tag(1.25)
            }.pickerStyle(.segmented)
            Toggle("Reduce Motion",isOn:Binding(get:{ systemReduceMotion || store.reduceMotion },set:{ store.reduceMotion = $0 }))
                .disabled(systemReduceMotion)
                .help(systemReduceMotion ? "Reduce Motion is on in System Settings." : "Use the motion slider instead of animation.")
            Toggle("Components",isOn: $store.showTree)
            Toggle("Inspector",isOn: $store.showInspector)
            Toggle("Results",isOn: $store.showShelf)
            NumberRow("Components width",store.treeWidth,"pt",by: 10) { store.treeWidth = $0.clamped(185,335) }
            NumberRow("Inspector width",store.inspectorWidth,"pt",by: 10) { store.inspectorWidth = $0.clamped(267,420) }
            NumberRow("Results height",store.shelfHeight,"pt",by: 10) { store.shelfHeight = $0.clamped(115,300) }
            Hint("Panels adapt to the available space. Drag the dividers to resize them.")
            Rule()
            Toggle("Snap moves to grid",isOn:$store.snap)
            NumberRow("Snap interval",store.snapStep*1000,by:0.25) { v in
                if (0.001...1000).contains(v) { store.snapStep = v / 1000 }
                else { store.error = "Choose a snap distance from 0.001 to 1,000 mm." }
            }
            HStack {
                Button("Reset layout") {
                    store.treeWidth = 226; store.inspectorWidth = 286; store.shelfHeight = 146
                    store.showTree = true; store.showInspector = true; store.showShelf = true
                    store.textScale = 1
                }
                Spacer()
                Button("Done") { store.sheet = nil }.keyboardShortcut(.defaultAction)
            }
        }.padding(20)
    }
}

struct StudioAction: Identifiable {
    let title, icon: String
    let action: () -> Void
    var id: String { title }
    init(_ title: String, _ icon: String, action: @escaping () -> Void) { self.title = title; self.icon = icon; self.action = action }
}

struct CommandPalette: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""
    @State private var focus = 0
    @FocusState private var active: Bool

    private var actions: [StudioAction] {
        var result = [StudioAction]()
        if store.workspace.hasViewport {
            result += [
                StudioAction("Frame all", "viewfinder") { store.fit() },
                StudioAction("Focus viewport","scope") { store.viewportFocus = UUID() },
                StudioAction("Toggle grid", "grid") { store.display.grid.toggle() },
                StudioAction("Toggle perspective", "view.3d") { store.camera.perspective.toggle() }
            ]
            if store.workspace.hasShelf {
                result.append(StudioAction("Toggle results", "rectangle.bottomthird.inset.filled") { store.showShelf.toggle() })
            }
        }
        result += [
            StudioAction("Open project…","folder") { store.chooseProject() },
            StudioAction("Save project", "square.and.arrow.down") { store.saveProject() },
            StudioAction("Learn · engineering lessons","graduationcap") { store.sheet = .learn },
            StudioAction("Workspace settings","slider.horizontal.3") { store.sheet = .settings },
            StudioAction("Toggle inspector", "sidebar.right") { store.showInspector.toggle() },
            StudioAction("Toggle components", "sidebar.left") { store.showTree.toggle() }
        ]
        if !store.scene.visible.isEmpty {
            result.append(StudioAction("Measure distance in Design", "ruler") { store.workspace = .design; store.pointer = .measure })
            result.append(StudioAction("Measure by reference point…","ruler") { store.selectLandmark() })
        }
        if store.history.canUndo { result.append(StudioAction("Undo","arrow.uturn.backward") { store.undo() }) }
        if store.history.canRedo { result.append(StudioAction("Redo","arrow.uturn.forward") { store.redo() }) }
        if let p = store.selected {
            if !p.locked && p.kind != .truss {
                if SolidKernel.available {
                    result.append(StudioAction("Add solid feature", "cube.transparent") { store.workspace = .design; store.openFeature() })
                }
                if p.kind == .sketch {
                    result.append(StudioAction("Edit sketch","pencil.and.outline") { store.workspace = .design; store.openSketch(p.id) })
                    if SolidKernel.available {
                        result.append(StudioAction("Extrude, revolve, sweep or loft", "square.stack.3d.up") { store.workspace = .design; store.openFeature(form:true) })
                    }
                }
            }
            result.append(StudioAction("Duplicate selection","plus.square.on.square") { store.workspace = .design; store.duplicate() })
            if store.canIsolate {
                result.append(StudioAction(store.isolation == nil ? "Isolate selection" : "Exit isolation","scope") { store.toggleIsolation() })
            }
            if store.workspace.hasViewport && !p.hidden {
                result.append(StudioAction("Frame selection", "scope") { store.fit(onlySelection:true) })
            }
            if store.workspace == .design || store.workspace == .assembly {
                result.append(StudioAction(p.hidden ? "Show selection" : "Hide selection","eye") { store.toggleVisibility(p.id) })
            }
        }
        result.append(StudioAction("Review proposal","doc.text.magnifyingglass") { store.sheet = .proposal })
        result.append(StudioAction("Git & revisions","arrow.triangle.branch") { store.sheet = .revisions })
        result.append(StudioAction("Import DXF profile","square.and.arrow.down") { store.importDXF() })
        result.append(StudioAction("Run checks","play.fill") { store.runChecks() })
        for workspace in Workspace.allCases { result.append(StudioAction(workspace.rawValue + " workspace",workspace.icon) { store.workspace = workspace }) }
        for kind in Shape.allCases { result.append(StudioAction("Add " + kind.title,kind.icon) { store.workspace = .design; store.add(kind) }) }
        if store.workspace.hasViewport {
            result.append(StudioAction("Save camera view","bookmark") { store.sheet = .view })
            for item in store.savedViews {
                result.append(StudioAction("Restore view · "+item.name,"bookmark") { store.restoreView(item) })
            }
            for view in ViewAngle.allCases { result.append(StudioAction("View · " + view.rawValue,"view.3d") { store.preset(view) }) }
        }
        let output = store.output
        for kind in ExportKind.allCases where output.issue(kind) == nil {
            result.append(StudioAction("Export " + kind.title + "…","square.and.arrow.up") { store.exportFile(kind) })
        }
        for example in Example.allCases { result.append(StudioAction("Open · " + example.rawValue,"folder") { store.newProject(example) }) }
        return query.isEmpty ? result : result.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    private func perform(_ action: StudioAction) {
        store.sheet = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(225))
            if store.sheet == nil && store.busy == nil { action.action() }
        }
    }

    var body: some View {
        let results = actions
        VStack(spacing: 10) {
            HStack {
                Image(systemName:"magnifyingglass")
                TextField("Find a tool, view or project",text:$query)
                    .textFieldStyle(.plain).fontUI(15).focused($active)
                    .onChange(of: query) { _,_ in focus = 0 }
                    .onSubmit { if results.indices.contains(focus) { perform(results[focus]) } }
                    .onKeyPress(.upArrow) { focus = max(0,focus-1); return .handled }
                    .onKeyPress(.downArrow) { focus = min(max(0,results.count-1),focus+1); return .handled }
            }.padding(11).background(Ink(scheme).field,in:RoundedRectangle(cornerRadius:8))
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 2) {
                        if results.isEmpty { Hint("No matching commands. Try “beam” or “view”.") }
                        ForEach(Array(results.enumerated()),id:\.element.id) { index, item in
                            Button { perform(item) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName:item.icon).frame(width: 19)
                                    Text(item.title)
                                    Spacer()
                                    if index == focus { Image(systemName:"return") }
                                }.padding(.horizontal, 10).frame(height:34).contentShape(Rectangle())
                            }.buttonStyle(QuietStyle(active:index==focus)).id(index)
                                .accessibilityLabel(item.title)
                                .accessibilityAddTraits(index == focus ? .isSelected : [])
                        }
                    }
                }.onChange(of:focus) { _,idx in proxy.scrollTo(idx) }
            }.frame(height:325)
        }.padding(14).onAppear { active = true }
    }
}
