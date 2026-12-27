import SwiftUI

struct StudioRoot: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        @Bindable var store = store
        let i = Ink(scheme)
        GeometryReader { geo in
            VStack(spacing: 0) {
                TopBar(width: geo.size.width)
                Rule()
                CommandBar(width: geo.size.width)
                Rule()
                WorkArea(width: geo.size.width, height: geo.size.height - 118)
                Rule()
                StatusBar()
            }
            .frame(width: geo.size.width,height: geo.size.height)
        }
        .frame(minWidth: 960, minHeight: 650)
        .background(i.base).foregroundStyle(i.label)
        .tint(i.accent)
        .disabled(store.busy != nil)
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)) { _ in store.finish() }
        .onDisappear { store.finish() }
        .overlay {
            if let label = store.busy {
                ZStack {
                    Color.black.opacity(0.18)
                    HStack(spacing:14) {
                        ProgressView().controlSize(.small)
                        Text(label).fontUI(14,.semibold)
                        Button("Cancel") { store.cancelRebuild() }.keyboardShortcut(.cancelAction)
                    }.padding(18).background(i.bar,in:RoundedRectangle(cornerRadius:12)).shadow(radius:15)
                }
            }
        }
        .preferredColorScheme(store.theme == .system ? nil : (store.theme == .dark ? .dark : .light))
        .sheet(item: $store.sheet) { item in StudioModal(sheet: item).environment(store) }
        .alert("Studio couldn’t complete that change",isPresented: Binding(get: { store.error != nil && store.sheet == nil },set: { if !$0 { store.error = nil } })) {
            Button("OK") { store.error = nil }
        } message: { Text(store.error ?? "") }
        .environment(\.studioScale,store.textScale)
    }
}

struct WorkArea: View {
    @Environment(StudioStore.self) private var store
    let width, height: Double
    var body: some View {
        @Bindable var store = store
        let compact = width < 1130
        let left = min(store.treeWidth, compact ? 193.0 : min(335, width*0.24))
        let right = min(store.inspectorWidth + (store.textScale-1)*150, compact ? 276.0 : min(420,width*0.31))
        let shelf = store.studying ? min(max(166,store.shelfHeight+51),height*0.39) : min(store.shelfHeight,max(113,height*0.35))
        HStack(spacing: 0) {
            if store.showTree {
                Outline().frame(width: left)
                ResizeBar(value: $store.treeWidth, range: 185...335, label: "Component panel width")
            }
            VStack(spacing: 0) {
                if store.workspace == .code {
                    CodeSpace()
                } else if store.workspace == .parameters {
                    ParametersSpace()
                } else if store.workspace == .cases {
                    CasesSpace()
                } else if store.workspace == .matrix {
                    DesignStudySpace()
                } else if store.workspace == .contacts {
                    ContactsSpace()
                } else if store.workspace == .verify {
                    RequirementsSpace()
                } else if store.workspace == .documentation {
                    Documentation()
                } else if store.workspace == .experiment {
                    NotebookSpace()
                } else if store.workspace == .optimize {
                    ExploreSpace()
                } else {
                Viewport()
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
                if store.showShelf {
                    ResizeBar(value: $store.shelfHeight, range: 115...300, label: "Result panel height", vertical: false, reverse: true)
                    if store.studying { StudyShelf().frame(height:shelf) }
                    else { ResultsShelf().frame(height:shelf) }
                }
                }
            }
            .layoutPriority(1)
            if store.showInspector {
                ResizeBar(value: $store.inspectorWidth, range: 267...420, label: "Inspector width", reverse: true)
                Inspector().frame(width: right)
            }
        }
    }
}

struct ResizeBar: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var label: String
    var vertical = true
    var reverse = false
    @State private var start: Double?
    @State private var hovered = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let i = Ink(scheme)
        Rectangle()
            .fill(hovered || start != nil ? i.accent : i.edge)
            .frame(width: vertical ? 1 : nil,height: vertical ? nil : 1)
            .overlay {
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .frame(width: vertical ? 8 : nil,height: vertical ? nil : 8)
                    .onHover { hovered = $0 }
                    .gesture(DragGesture(minimumDistance: 1,coordinateSpace: .global)
                        .onChanged { point in
                            if start == nil { start = value }
                            let delta = vertical ? point.translation.width : point.translation.height
                            value = ((start ?? value) + delta * (reverse ? -1 : 1)).clamped(range.lowerBound, range.upperBound)
                        }.onEnded { _ in start = nil })
            }.zIndex(1)
            .accessibilityElement().accessibilityLabel(label).accessibilityValue("\(Int(value)) points")
            .accessibilityAdjustableAction { direction in value = (value + (direction == .increment ? 15 : -15)).clamped(range.lowerBound,range.upperBound) }
    }
}

struct TopBar: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var width: Double
    var body: some View {
        let i = Ink(scheme)
        let compressed = width < 1190 || store.textScale > 1.10
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                BrandMark().frame(width: 29,height: 29)
                VStack(alignment: .leading, spacing: 1) {
                    Text("IKARUS SPANVYR").font(.system(size: 12.5,weight: .bold)).tracking(0.7)
                    Text("Engineering Studio").font(.system(size: 10.5,weight: .medium)).foregroundStyle(i.muted)
                }.fixedSize().accessibilityElement(children: .combine)
            }
            .frame(minWidth: compressed ? 146 : 177,alignment: .leading)
            Spacer(minLength: 0)
            if width < 1050 || store.textScale > 1.10 {
                Menu {
                    ForEach(Workspace.modes) { tool in
                        Button { store.workspace = tool } label: {
                            Label(tool.rawValue,systemImage:store.workspace.primary == tool ? "checkmark" : tool.icon)
                        }
                    }
                } label: {
                    Label(store.workspace.primary.rawValue,systemImage:store.workspace.primary.icon).fontUI(13,.semibold)
                }.menuStyle(.borderlessButton).fixedSize()
                    .accessibilityLabel("Workspace").accessibilityValue(store.workspace.primary.rawValue)
            } else {
            ForEach(Workspace.modes) { tool in
                let active = store.workspace.primary == tool
                Button { store.workspace = tool } label: {
                    HStack(spacing: 6) {
                        if !compressed { Image(systemName: tool.icon).fontUI(14,.medium) }
                        Text(tool.rawValue).fontUI(12.5,active ? .semibold : .medium)
                    }
                    .fixedSize().padding(.horizontal, compressed ? 6 : 12).frame(height: 32).contentShape(Rectangle())
                }
                .buttonStyle(QuietStyle(active: active))
                .accessibilityAddTraits(active ? .isSelected : [])
            }
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Tool("Git & revisions","arrow.triangle.branch") { store.sheet = .revisions }
                Tool("Command palette","command",help: "Command palette · ⌘K") { store.sheet = .commands }.keyboardShortcut("k")
                Tool("Learn","graduationcap",words:!compressed,help:"Lessons and controls · ⇧⌘/") { store.sheet = .learn }
                Tool("Settings","slider.horizontal.3") { store.sheet = .settings }
                Rule(vertical:true).frame(height: 20).padding(.horizontal,4)
                Tool("Save","square.and.arrow.down",words: !compressed,help: "Save project · ⌘S") { store.saveProject() }
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 48)
        .background(i.bar)
    }
}

struct CommandBar: View {
    @Environment(EditCommands.self) private var edits
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var width: Double
    var body: some View {
        let i = Ink(scheme)
        let compact = width < 1100 || store.textScale > 1.1
        HStack(spacing: 4) {
            Tool("Components","sidebar.left",active:store.showTree) { store.showTree.toggle() }
            ProjectMenu().frame(minWidth: 115,maxWidth: compact ? 145 : 182,alignment:.leading)
            divider
            Tool("Undo","arrow.uturn.backward",help:"Undo · ⌘Z") { edits.perform(store) }.keyboardShortcut("z").disabled(!edits.available(store))
            Tool("Redo","arrow.uturn.forward",help:"Redo · ⇧⌘Z") { edits.perform(store,redo:true) }.keyboardShortcut("z",modifiers:[.command,.shift]).disabled(!edits.available(store,redo:true))
            divider
            if store.workspace.primary == .verify {
                Tool("Checks","checklist",active:store.workspace == .verify,words:!compact) { store.workspace = .verify }
                Tool("Interference","square.on.square",active:store.workspace == .contacts,words:!compact) { store.workspace = .contacts }
                Tool("Design study","chart.bar.xaxis",active:store.workspace == .matrix,words:!compact && width >= 1250) { store.workspace = .matrix }
                Tool("Optimize","chart.dots.scatter",active:store.workspace == .optimize,words:!compact) { store.workspace = .optimize }
                Tool("Experiment","testtube.2",active:store.workspace == .experiment,words:!compact) { store.workspace = .experiment }
                divider
            }
            if store.workspace == .code {
                Tool("Parameters","function",words:true) { store.workspace = .parameters }
                Tool("Review proposal","doc.text.magnifyingglass",words:!compact) { store.sheet = .proposal }
                Tool("Inspect design","cube",words:true) { store.workspace = .design }
            } else if store.workspace == .parameters {
                Tool("Back to Design","chevron.left",words:true) { store.workspace = .design }
                Tool("Parameters","function",active:true,words:!compact) { store.showInspector = true }
                Tool("Interference","square.on.square",words:!compact) { store.workspace = .contacts }
                Tool("Load cases","chart.xyaxis.line",words:!compact) { store.workspace = .cases }
                Tool("Design study","chart.bar.xaxis",words:!compact && width >= 1170) { store.workspace = .matrix }
                Tool("Run checks","play.fill",words:!compact) { store.runChecks() }
            } else if store.workspace == .cases {
                Tool("Back to Simulation","chevron.left",words:true) { store.workspace = .simulation }
                Tool("Load cases","chart.xyaxis.line",active:true,words:!compact) { store.showInspector = true }
                Tool("Duplicate case","plus.square.on.square",words:!compact) { store.addCase() }
                    .disabled(store.selectedLoad == nil || store.selected?.locked != false || (store.selected?.scenarios.count ?? 0) >= 16)
                Tool("Run checks","play.fill",words:!compact) { store.runChecks() }
            } else if store.workspace == .matrix {
                Tool("Parameters","function",words:!compact && width >= 1340) { store.workspace = .parameters }
                if store.lab.running {
                    Tool("Cancel study","stop.fill",words:!compact) { store.lab.clear() }
                } else {
                    Tool("Run study","play.fill",words:!compact,primary:true) { store.lab.run(store.project,store.scene) }
                }
            } else if store.workspace == .contacts {
                Tool("Parameters","function",words:!compact && width > 1230) { store.workspace = .parameters }
                if store.inspectionID == nil {
                    Tool("Inspect fit","play.fill",words:!compact,primary:true) { store.inspectFit() }
                } else {
                    Tool("Cancel inspection","stop.fill",words:!compact) { store.clearInspection() }
                }
            } else if store.workspace == .verify {
                Tool("Run checks","play.fill",words:!compact,primary:true) { store.runChecks() }
            } else if store.workspace == .documentation {
                DocumentTools(compact:compact)
            } else if store.workspace == .experiment {
                NotebookTools(compact:true)
            } else if store.workspace == .optimize {
                ExploreTools(compact:true)
            } else if store.workspace == .assembly {
                Tool("Back to Design","chevron.left",words:!compact) { store.workspace = .design }
                AssemblyTools(compact:compact)
                Tool("Interference","square.on.square",words:width>1240 && !compact) { store.workspace = .contacts }
            } else if store.studying {
                Tool("Load cases","chart.xyaxis.line",words:!compact) { store.workspace = .cases }
                StudyTools(compact:compact || width<1190)
            } else {
            Tool("Parameters","function",words:!compact) { store.workspace = .parameters }
            Tool("Assembly","square.3.layers.3d",words:!compact) { store.workspace = .assembly }
            InsertMenu()
            ForEach(PointerTool.allCases) { mode in
                Tool(mode.rawValue,mode.icon,active:store.pointer == mode,words: !compact && width >= 1190 && mode != .pan, help: mode.help) {
                    store.pointer = mode
                }
            }
            divider
            Tool("Snap","dot.scope",active:store.snap,words:!compact,help:"Snap moves to \(millimetres(store.snapStep))") { store.snap.toggle() }
            Tool("Duplicate","plus.square.on.square",help:"Duplicate · ⌘D") { store.duplicate() }.disabled(store.selected == nil)
            Tool("Delete","trash",help:"Delete selection · ⌘⌫") { store.deleteSelected() }.disabled(store.selected?.locked != false)
            }
            Spacer(minLength: 3)
            if store.workspace.hasShelf { Tool("Results","rectangle.bottomthird.inset.filled",active:store.showShelf) { store.showShelf.toggle() } }
            Tool("Inspector","sidebar.right",active:store.showInspector) { store.showInspector.toggle() }
        }
        .padding(.horizontal, 12).frame(height: 42)
        .background(i.panel)
    }
    var divider: some View { Rule(vertical:true).frame(height: 20).padding(.horizontal,5) }
}

struct ProjectMenu: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Menu {
            Button("Import DXF profile…") { store.importDXF() }
            Button("Open…") { store.chooseProject() }
            Button("Save") { store.saveProject() }
            Button("Save As…") { store.saveProject(as: true) }
            Button("Rename…") { store.sheet = .rename }
            Divider()
            ForEach(Example.allCases) { item in
                Button(item == .blank ? "New Project" : "Example · " + item.rawValue) { store.newProject(item) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(store.project.title).fontUI(13,.semibold).lineLimit(1).truncationMode(.middle)
                if store.isDirty { Circle().fill(Ink(scheme).orange).frame(width: 6,height: 6) }
                Image(systemName: "chevron.down").fontUI(9,.bold)
            }.padding(.leading,5).frame(height: 31)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden)
        .accessibilityLabel("Project menu. " + store.project.title + (store.isDirty ? ", modified" : ""))
    }
}

struct StatusBar: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let i = Ink(scheme)
        HStack(spacing: 9) {
            Image(systemName: store.isDirty ? "pencil.circle" : "internaldrive").foregroundStyle(store.isDirty ? i.orange : i.muted)
            Text(store.isDirty ? "Modified" : "Local project").fixedSize()
            Rule(vertical:true).frame(height: 13).padding(.horizontal, 5)
            Text(store.message ?? (store.workspace.status ?? store.pointer.help)).lineLimit(1)
            Spacer()
            Text("\(store.displayed.visible.count) visible").fixedSize()
            Rule(vertical:true).frame(height: 13)
            Text("mm · N · kg").fixedSize()
            Rule(vertical:true).frame(height: 13)
            Text("SPANVYR 0.5.0").fixedSize()
        }
        .fontUI(11.5,.medium).foregroundStyle(i.muted)
        .padding(.horizontal, 15).frame(height: 27).background(i.base)
    }
}
