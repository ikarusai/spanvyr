import SwiftUI

@main struct StudioApp: App {
    @State private var store: StudioStore
    @State private var started = false
    @State private var edits = EditCommands()
    init() {
        #if STUDIO_CHECKS
        let testPath = ProcessInfo.processInfo.environment["STUDIO_OUTPUT"] ?? NSTemporaryDirectory()
        let state = StudioStore(recovery: URL(fileURLWithPath: testPath).appendingPathComponent("Draft.spanvyr"))
        #else
        let state = StudioStore(initial:Example.gantry.project(),recovery: ProjectFile.recoveryURL)
        #endif
        state.recoverIfNeeded()
        _store = State(initialValue: state)
    }

    var body: some SwiftUI.Scene {
        Window("IKARUS SPANVYR · Engineering Studio", id: "studio") {
            StudioRoot()
                .environment(store)
                .environment(edits)
                .onReceive(NotificationCenter.default.publisher(for:NSControl.textDidChangeNotification)) { edits.changed($0.object) }
                .onReceive(NotificationCenter.default.publisher(for:NSControl.textDidEndEditingNotification)) { edits.ended($0.object) }
                #if STUDIO_CHECKS
                .environment(\.accessibilityEnabled,true)
                #endif
                .onOpenURL { url in store.loadProject(url) }
                .task {
                    #if STUDIO_CHECKS
                    if !started {
                        started = true
                        await EntryCheck.run(store)
                    }
                    #endif
                }
        }
        .defaultSize(width: 1410, height: 880)
        .windowResizability(.contentMinSize)
        .commands { StudioCommands(store: store,edits: edits,undoAvailable:edits.available(store),redoAvailable:edits.available(store,redo:true)) }
    }
}

struct StudioCommands: Commands {
    var store: StudioStore
    let edits: EditCommands
    let undoAvailable, redoAvailable: Bool
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Project") { store.newProject(.blank) }.keyboardShortcut("n")
            Button("Import DXF Profile…") { store.importDXF() }
            Button("Open…") { store.chooseProject() }.keyboardShortcut("o")
            Menu("Example Projects") {
                ForEach(Example.allCases) { example in Button(example.rawValue) { store.newProject(example) } }
            }
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save") { store.saveProject() }.keyboardShortcut("s")
            Button("Save As…") { store.saveProject(as: true) }.keyboardShortcut("s",modifiers:[.command,.shift])
            Menu("Export") {
                ForEach(ExportKind.allCases) { kind in
                    Button(kind.title+"…") { store.exportFile(kind) }.disabled(store.output.issue(kind) != nil || store.busy != nil)
                }
            }
            Button("Preview Report") { store.workspace = .documentation; store.documentTab = .report }.keyboardShortcut("p")
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") { edits.perform(store) }.keyboardShortcut("z").disabled(!undoAvailable)
            Button("Redo") { edits.perform(store,redo:true) }.keyboardShortcut("z",modifiers:[.command,.shift]).disabled(!redoAvailable)
        }
        CommandMenu("Studio") {
            Button("Git & Revisions…") { store.sheet = .revisions }.keyboardShortcut("g",modifiers:[.command,.shift])
            Button("Run Checks") { store.runChecks() }.keyboardShortcut("r")
            Button("Command Palette…") { store.sheet = .commands }.keyboardShortcut("k")
            Menu("Workspaces") {
                ForEach(Array(Workspace.allCases.prefix(8).enumerated()),id:\.offset) { index,mode in
                    Button(mode.rawValue) { store.workspace = mode }
                        .keyboardShortcut(KeyEquivalent(Character(String(index+1))),modifiers:[.command])
                }
                Divider()
                Button("Parameters") { store.workspace = .parameters }.keyboardShortcut("9")
                Button("Load cases") { store.workspace = .cases }.keyboardShortcut("l",modifiers:[.command,.option])
                Button("Interference") { store.workspace = .contacts }.keyboardShortcut("r",modifiers:[.command,.option])
                Button("Design study") { store.workspace = .matrix }.keyboardShortcut("y",modifiers:[.command,.option])
            }
            Button("Workspace Settings…") { store.sheet = .settings }.keyboardShortcut(",")
            Divider()
            Menu("Add Component") {
                ForEach(Shape.allCases) { kind in Button(kind.title) { store.add(kind) } }
            }
            Button("Duplicate Selection") { store.duplicate() }.keyboardShortcut("d").disabled(store.selected == nil)
            Button("Delete Selection") { store.deleteSelected() }.keyboardShortcut(.delete).disabled(store.selected?.locked != false)
            Button("Previous Component") { store.adjacent(-1) }.keyboardShortcut("[")
            Button("Next Component") { store.adjacent(1) }.keyboardShortcut("]")
            Divider()
            Button("Measure by Reference Point…") { store.selectLandmark() }
                .keyboardShortcut("l",modifiers:[.command,.shift]).disabled(store.scene.visible.isEmpty)
            Button("Focus Viewport") { store.viewportFocus = UUID() }
                .keyboardShortcut("v",modifiers:[.option,.command]).disabled(!store.workspace.hasViewport)
            Button("Frame All") { store.fit() }.keyboardShortcut("0").disabled(!store.workspace.hasViewport)
            Button(store.isolation == nil ? "Isolate Selection" : "Exit Isolation") { store.toggleIsolation() }
                .keyboardShortcut("i",modifiers:[.command,.option]).disabled(!store.canIsolate)
            Button("Save Camera View…") { store.sheet = .view }.keyboardShortcut("b",modifiers:[.command,.shift]).disabled(!store.workspace.hasViewport)
            Button("Frame Selected") { store.fit(onlySelection: true) }.keyboardShortcut("f",modifiers:[.command,.shift]).disabled(!store.workspace.hasViewport || store.selected == nil)
            Button("Toggle Projection") { store.camera.perspective.toggle() }.keyboardShortcut("p",modifiers:[.command,.option]).disabled(!store.workspace.hasViewport)
            Menu("View Direction") { ForEach(ViewAngle.allCases) { v in Button(v.rawValue) { store.preset(v) } } }.disabled(!store.workspace.hasViewport)
            Button("Components") { store.showTree.toggle() }.keyboardShortcut("1",modifiers:[.command,.option])
            Button("Inspector") { store.showInspector.toggle() }.keyboardShortcut("2",modifiers:[.command,.option])
            Button("Results") { store.showShelf.toggle() }.keyboardShortcut("3",modifiers:[.command,.option]).disabled(!store.workspace.hasShelf)
        }
        CommandGroup(replacing: .help) {
            Button("Studio Guide") { store.sheet = .learn }.keyboardShortcut("/",modifiers: [.command,.shift])
        }
    }
}
