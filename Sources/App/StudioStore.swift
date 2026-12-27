import Foundation
import Observation
import simd

enum Workspace: String, CaseIterable, Identifiable, Hashable {
    case design = "Design", code = "Code", simulation = "Simulation", verify = "Verify", documentation = "Export"
    case assembly = "Assembly", optimize = "Optimize", experiment = "Experiment"
    case parameters = "Parameters", cases = "Load cases", contacts = "Interference"
    case matrix = "Design study"
    static let modes: [Self] = [.design,.code,.simulation,.verify,.documentation]
    var primary: Self {
        switch self {
        case .assembly, .parameters: .design
        case .cases: .simulation
        case .optimize, .experiment, .contacts, .matrix: .verify
        default: self
        }
    }
    var id: Self { self }
    var hasViewport: Bool { hasShelf || self == .parameters || self == .contacts }
    var hasShelf: Bool { self == .design || self == .assembly || self == .simulation }
    var status: String? {
        switch self {
        case .parameters: "Project formulas · Return to apply · Escape to cancel"
        case .cases: "Independent beam cases · Signed curves · Absolute peaks"
        case .contacts: "Nominal fit · Includes hidden production copies"
        case .matrix: "Independent samples · Ranked by modeled assembly mass"
        case .simulation: "Static study · Click to inspect · Drag to orbit"
        case .optimize: "Beam design · Minimum mass under elastic limits"
        case .experiment: "Displacement · Positive down · Saved trials keep their own inputs"
        case .documentation: "Undeformed model · Component exports use local coordinates"
        default: nil
        }
    }
    var icon: String {
        switch self {
        case .design: "cube"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .parameters: "function"
        case .cases: "chart.xyaxis.line"
        case .contacts: "square.on.square"
        case .matrix: "chart.bar.xaxis"
        case .verify: "checkmark.seal"
        case .assembly: "square.3.layers.3d"
        case .simulation: "waveform.path.ecg"
        case .optimize: "chart.dots.scatter"
        case .experiment: "testtube.2"
        case .documentation: "square.and.arrow.up"
        }
    }
}

enum Shelf: String, CaseIterable, Identifiable {
    case properties = "Properties", history = "History", quality = "Mesh", console = "Console"
    var id: Self { self }
}

enum PointerTool: String, CaseIterable, Identifiable {
    case select = "Select", move = "Move", measure = "Measure", pan = "Pan"
    var id: Self { self }
    var icon: String {
        switch self {
        case .select: "cursorarrow"
        case .move: "arrow.up.and.down.and.arrow.left.and.right"
        case .measure: "ruler"
        case .pan: "hand.raised"
        }
    }
    var help: String {
        switch self {
        case .select: "Click to select · Drag to orbit · Shift-drag to pan"
        case .move: "Drag a component in the view plane · Set exact values in Placement"
        case .measure: "Pick two surfaces to measure a distance"
        case .pan: "Drag to pan · Scroll to zoom"
        }
    }
}

enum StudioTheme: String, CaseIterable, Identifiable {
    case system = "System", light = "Light", dark = "Dark"
    var id: Self { self }
}

enum StudioSheet: String, Identifiable {
    case proposal, revisions, commands, rename, settings, learn, sketch, feature, elements, landmark, view
    var id: Self { self }
}

struct Snapshot: Equatable {
    var project: Project
    var selected: UUID?
    var solidCache: SolidCache?
    static func == (a: Self, b: Self) -> Bool { a.project == b.project && a.selected == b.selected }
}

@MainActor @Observable final class StudioStore {
    private(set) var project: Project
    private(set) var scene: Scene
    private(set) var selection: UUID?
    private(set) var history = History<Snapshot>()
    private(set) var fileURL: URL?
    private var saved: Project?
    @ObservationIgnored private var journal: RecoveryJournal
    private(set) var busy: String?
    @ObservationIgnored private var currentJob: UUID?
    @ObservationIgnored private var job: Task<Scene, Error>?
    @ObservationIgnored private var exportJob: Task<Data, Error>?
    var log = ["Ready · Local workspace"]
    func record(_ entry: String) {
        log.append(entry)
        if log.count > 120 { log.removeFirst(log.count-120) }
    }
    var error: String? { didSet { if let error { record("Error · " + error) } } }
    var message: String? { didSet { if let message { record(message) } } }
    var sheet: StudioSheet?
    var sketchTarget: UUID?
    var featureTarget: Part?
    var featureEditing: Feature?
    var editingForm = false
    var workspace = Workspace.design {
        didSet { if oldValue != workspace { transition(from:oldValue) } }
    }
    private(set) var study = Study.none("Select a beam or truss.")
    private(set) var studyScene: Scene?
    var field = Field.stress {
        didSet { if field != oldValue { refreshField() } }
    }
    var documentTab = DocumentTab.drawing
    var outputScope = OutputScope.assembly
    var exploration = Exploration.search
    var challenge = Challenge.light
    var searchResult: Sweep?
    var searchError: String?
    var candidateID: Int?
    var focusFeasible = true {
        didSet {
            if focusFeasible && candidate?.feasible != true, let best = currentSweep?.best { candidateID = best.id }
        }
    }
    var notebookSource = ReadingSource.manual
    var selectedReading: UUID?
    var readingDraft = ReadingDraft()
    private var draftSpecimen: UUID?
    var probe = 0.5
    var jointIndex = 0
    var memberIndex = 0
    var showLoads = true
    var reduceMotion = false
    var playing = false
    var actualScale = false {
        didSet { if oldValue != actualScale { refreshField() } }
    }
    var phase = 1.0
    private var formerCamera = Camera()
    private var formerDisplay = DisplaySettings()
    var gain: Double { (actualScale ? 1 : study.gain) * phase }
    var studying: Bool { workspace == .simulation }
    var shelf = Shelf.properties
    var pointer = PointerTool.select {
        didSet { if pointer != .measure { measures = [] } }
    }
    var measures = [V3]()
    var viewportFocus = UUID()
    var camera = Camera()
    var display = DisplaySettings() {
        didSet { if oldValue.cut != display.cut { refreshSlice() } }
    }
    var explode = 0.0 { didSet { if oldValue != explode { refreshAssembly() } } }
    private(set) var explodedScene: Scene?
    private(set) var slice: Slice?
    var worldPlacement = false
    var assemblyTab = AssemblyTab.joints
    var showTree = true
    var showInspector = true
    var showShelf = true
    var treeWidth = 226.0
    var inspectorWidth = 286.0
    var shelfHeight = 146.0
    var theme = StudioTheme.light
    var textScale = 1.0
    var snap = false
    var snapStep = 0.001
    var collapsed = Set<String>()
    var search = ""
    var partFilter = PartFilter.all
    let lab = DesignLab()
    var isolation: Scene?
    var returnCamera: Camera?
    var activeCase = NamedLoad.baseName
    var envelopeField = EnvelopeField.displacement
    var inspected: FitAudit?
    var inspectionProblem: String?
    var inspectionScene: Scene?
    var inspectionOptions = FitOptions() {
        didSet { if oldValue != inspectionOptions { clearInspection() } }
    }
    var inspectionID: UUID?
    @ObservationIgnored var inspectionTask: Task<FitAudit,Error>?
    var pairID: Int?
    var pairOnly = false
    var isDirty: Bool { saved != project }
    var selected: Part? { project.part(selection) }
    var body: Body? { scene.body(selection) }
    var snapshot: Snapshot { Snapshot(project: project, selected: selection, solidCache:scene.cache) }
    var displayed: Scene {
        if studying { return studyScene ?? scene }
        if workspace == .contacts { return inspectionScene ?? scene }
        return isolation ?? explodedScene ?? scene
    }
    var distance: Double? { measures.count == 2 ? (measures[1] - measures[0]).norm : nil }

    init(initial: Project = Example.rig.project(), recovery: URL? = nil) {
        self.journal = RecoveryJournal(recovery)
        do {
            self.scene = try Scene.evaluate(initial)
            self.project = initial
            self.saved = initial
            self.selection = initial.parts.first?.id
        } catch {
            self.project = Project(title: "Untitled", parts: [])
            self.scene = Scene()
            self.error = error.localizedDescription
        }
        refreshStudy()
        fit()
    }

    func fit(onlySelection: Bool = false) {
        let model = displayed
        if studying && selected?.kind == .truss {
            // Orphan nodes have no mesh yet. They still need a visible, editable location.
            camera.fit(points:model.framingPoints + trussPoints.map { V3($0,0) })
        } else if onlySelection, let b = model.body(selection), !b.part.hidden {
            camera.fit(points: b.geometry.mesh.bounds.corners.map(b.frame.point))
        } else { camera.fit(points: model.framingPoints) }
    }

    func preset(_ angle: ViewAngle) {
        camera.angles = angle.angles
        camera.perspective = false
        fit()
    }

    func selectLandmark() {
        guard !scene.visible.isEmpty else { error = "Show a component before choosing a point."; return }
        workspace = .design
        pointer = .measure
        sheet = .landmark
    }

    func measure(_ point:V3) {
        guard point.finite, pointer == .measure else { return }
        if measures.count >= 2 { measures = [] }
        measures.append(point)
    }

    var trussPoints: [V2] {
        if case .truss(let t) = study {
            return t.truss.nodes.indices.map { t.truss.nodes[$0].point + t.displacements[$0]*gain }
        }
        return selected?.truss?.nodes.map(\.point) ?? []
    }

    func pick(at p: V2, size: V2) {
        if studying, let graph = selected?.truss, pointer != .measure {
            let lens = camera.lens(size)
            let markers = trussPoints.map { lens.project(V3($0,0)) }
            // Joints have priority over adjacent bars, even for a graph with no valid solution.
            if let j = markers.indices.min(by:{ (markers[$0]-p).norm < (markers[$1]-p).norm }),
               (markers[j]-p).norm <= 11 {
                jointIndex = j
                return
            }
            var best = max(6, (selected?.size.radius ?? 0)*lens.scale + 3)
            for (i,bar) in graph.bars.enumerated() {
                let a = markers[bar.a], delta = markers[bar.b]-a
                let fraction = (simd_dot(p-a,delta)/max(1e-16,simd_length_squared(delta))).clamped(0,1)
                let distance = (a+delta*fraction-p).norm
                if distance < best { best = distance; memberIndex = i }
            }
            return
        }
        let model = displayed
        let bounds = model.bounds, plane = display.cut
        let hit = model.picking(camera.lens(size).ray(at: p)) { plane?.keeps($0, in: bounds) ?? true }
        if pointer == .measure {
            if let point = hit?.point { measure(point) }
        } else if studying {
            if case .beam = study, let station = hit?.location { probe = station }
        } else { select(hit?.id) }
    }

    func select(_ id: UUID?) {
        finish()
        let changed = selection != id
        if changed { exitIsolation(); activeCase = NamedLoad.baseName }
        selection = project.part(id)?.id
        if changed {
            jointIndex = 0; memberIndex = 0; probe = 0.5
            refreshStudy()
            if studying { fitStudy() }
        }
        if let group = selected?.group { collapsed.remove(group) }
        message = nil
    }

    func adjacent(_ step: Int) {
        let parts = project.parts
        guard !parts.isEmpty else { return }
        let i = parts.firstIndex { $0.id == selection } ?? (step > 0 ? -1 : 0)
        select(parts[(i + step + parts.count) % parts.count].id)
    }

    @discardableResult
    func transact(_ title: String, key: String? = nil, verify: ((Scene) throws -> Void)? = nil,
                  _ change: (inout Snapshot) throws -> Void) -> Bool {
        guard busy == nil else { return false }
        var next = snapshot
        do {
            try change(&next)
            for i in next.project.parts.indices where next.project.parts[i].parameterCode != nil {
                let p = next.project.parts[i]
                if ParameterCode.source(p) != p.parameterCode { next.project.parts[i].parameterCode = nil }
            }
            next.project.updateFormat()
            guard next.project != project else { return true }
            let frozen = next, old = snapshot
            if try needsRebuild(frozen.project) {
                regenerate(frozen.project, title:"Rebuilding solids") { [weak self] evaluated in
                    guard let self else { return }
                    do { try verify?(evaluated) }
                    catch { self.error = error.localizedDescription; return }
                    self.history.record(old:old,action:title)
                    self.install(frozen,evaluated)
                    self.message = title
                    self.backup()
                }
            } else {
                let evaluated = try Scene.evaluate(next.project, previous: scene)
                try verify?(evaluated)
                history.record(old: old, action: title, key: key)
                install(next, evaluated)
                message = title
                if key == nil { backup() }
            }
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func editPart(_ title: String, key: String? = nil, id: UUID? = nil, allowLocked: Bool = false,
                  verify: ((Scene) throws -> Void)? = nil,
                  _ change: (inout Part) throws -> Void) -> Bool {
        let target = id ?? selection
        return transact(title, key:key, verify:verify) { next in
            guard let i = next.project.parts.firstIndex(where: { $0.id == target }) else { throw StudioError("Select a component first.") }
            try require(allowLocked || !next.project.parts[i].locked, "Unlock this component to edit it.")
            try change(&next.project.parts[i])
        }
    }

    func openSketch(_ id: UUID? = nil) {
        sketchTarget = id
        sheet = .sketch
    }

    func commitSketch(_ sketch: Sketch, depth: Double) -> Bool {
        if let id = sketchTarget {
            return editPart("Edit profile", id: id) { part in
                part.sketch = sketch
                part.size.width = depth
            }
        }
        var p = Part.make(.sketch)
        p.sketch = sketch
        p.size.width = depth
        p.name = project.numbered("Custom profile")
        let b = scene.bounds
        if !b.empty, let loop = try? sketch.outline(), let left = loop.map({ $0.x }).min() {
            p.pose.origin = V3(b.high.x + 0.012 - left,b.center.y,b.center.z)
        }
        if transact("Extrude sketch", { next in next.project.parts.append(p); next.selected = p.id }) {
            fit()
            return true
        }
        return false
    }

    func add(_ kind: Shape) {
        if kind == .sketch { openSketch(); return }
        var part = Part.make(kind)
        part.name = project.numbered(part.name)
        let b = scene.bounds
        if !b.empty {
            let half = -((try? Primitives.build(part).mesh.bounds.low.x) ?? -part.size.radius)
            part.pose.origin = V3(b.high.x + half + 0.012, b.center.y, b.center.z)
        }
        if transact("Add \(kind.title)", { next in next.project.parts.append(part); next.selected = part.id }) {
            search = ""
            partFilter = .all
            collapsed.remove(part.group)
            fit()
        }
    }

    func duplicate() {
        guard var p = selected else { return }
        p.id = UUID()
        p.name = project.numbered(String(p.name.prefix(18)))
        p.locked = false
        p.hidden = false
        p.pose = body?.frame.pose ?? p.pose
        p.joint = nil
        p.pose.origin.z += (body?.bounds.span.z ?? 0.04) + 0.01
        if transact("Duplicate", { next in next.project.parts.append(p); next.selected = p.id }) { fit() }
    }

    func deleteSelected() {
        guard let p = selected else { return }
        transact("Delete \(p.name)") { next in
            try require(!p.locked, "Unlock this component before deleting it.")
            for j in next.project.parts.indices where next.project.parts[j].joint?.parent == p.id {
                let child = next.project.parts[j]
                guard let world = scene.frames[child.id] else { throw StudioError("Cannot detach a child component.") }
                next.project.parts[j].pose = world.pose
                next.project.parts[j].joint = nil
            }
            next.project.parts.removeAll { $0.id == p.id }
            next.selected = next.project.parts.first?.id
        }
    }

    func move(to local: V3, key: String? = nil) {
        let step = snapStep
        let point = snap ? (local / step).rounded(.toNearestOrAwayFromZero) * step : local
        editPart("Move component", key: key) { $0.pose.origin = point }
    }

    func toggleVisibility(_ id: UUID) {
        editPart("Toggle visibility", id: id, allowLocked: true) { $0.hidden.toggle() }
    }

    func toggleLock(_ id: UUID) {
        editPart("Toggle lock", id: id, allowLocked: true) { $0.locked.toggle() }
    }

    private func install(_ next: Snapshot, _ evaluated: Scene) {
        let was = selection
        clearInspection()
        lab.clear()
        project = next.project
        scene = evaluated
        selection = next.project.part(next.selected)?.id
        if was != selection || selected?.hidden != false { exitIsolation() }
        else if isolation != nil { refreshIsolation() }
        if selected?.scenarios.contains(where:{ $0.name == activeCase }) != true || was != selection {
            activeCase = NamedLoad.baseName
        }
        if let first = inspectionOptions.first, project.part(first) == nil {
            inspectionOptions.first = nil
            inspectionOptions.second = nil
        }
        if let second = inspectionOptions.second, project.part(second) == nil { inspectionOptions.second = nil }
        measures = []
        refreshAssembly()
        if was != selection { jointIndex = 0; memberIndex = 0 }
        refreshStudy()
        if studying && was != selection { fitStudy() }
    }

    func finish() {
        if history.isGrouping { history.finish(); backup() }
    }

    func undo() { travel(forward: false) }
    func redo() { travel(forward: true) }

    private func travel(forward: Bool) {
        guard busy == nil else { return }
        var nextHistory = history
        let title = forward ? history.future.last?.title : history.past.last?.title
        guard let state = forward ? nextHistory.redo(current: snapshot) : nextHistory.undo(current: snapshot) else { return }
        do {
            var previous = scene
            previous.cache = state.solidCache
            let model = try Scene.evaluate(state.project, previous: previous)
            history = nextHistory
            install(state, model)
            message = (forward ? "Redo " : "Undo ") + (title ?? "")
            backup()
        } catch { self.error = error.localizedDescription }
    }

    func replace(_ document: Project, url: URL? = nil, recovered: Bool = false, evaluated: Scene? = nil) throws {
        if let url { try journal.requireDocument(url) }
        let model = try evaluated ?? Scene.evaluate(document, previous:scene)
        if !recovered { try journal.clear() }
        exitIsolation()
        install(Snapshot(project: document, selected: document.parts.first?.id), model)
        history = History()
        fileURL = url
        saved = recovered ? nil : document
        workspace = .design
        exploration = .search
        outputScope = .assembly
        documentTab = .drawing
        searchResult = nil
        readingDraft = ReadingDraft()
        selectedReading = nil
        notebookSource = document.readings.first?.source ?? .manual
        camera = Camera()
        display.cut = nil
        explode = 0
        pointer = .select
        collapsed = []
        search = ""
        partFilter = .all
        inspectionOptions = FitOptions()
        activeCase = NamedLoad.baseName
        envelopeField = .displacement
        probe = 0.5
        error = nil
        message = recovered ? "Recovered local changes · Save As to keep a copy" : nil
        fit()
    }

    /// Check the proposed file before asking about unsaved changes. The decision
    /// can itself save to that exact destination or replace it via Save As.
    func open(_ url: URL, approving: () throws -> Bool = { true }) throws {
        try require(busy == nil,"Finish or cancel the current operation before opening another project.")
        try journal.requireDocument(url)
        let candidate = try ProjectFile.load(url)
        try require(SolidKernel.available || !candidate.parts.contains(where:\.requiresKernel),SolidKernel.missing)
        guard try approving() else { return }
        // Read the final bytes after any modal decision, even for aliases of the same file.
        try present(ProjectFile.load(url), url:url)
    }

    func save(to url: URL) throws {
        try require(busy == nil,"Finish or cancel the current operation before saving.")
        try journal.requireDocument(url)
        history.finish()
        try ProjectFile.save(project, to: url)
        fileURL = url
        saved = project
        message = "Saved \(url.lastPathComponent)"
        try journal.clear()
    }

    func recoverIfNeeded() {
        guard let recoveryURL = journal.url else { return }
        do {
            guard let bytes = try journal.read() else { return }
            let doc = try ProjectFile.decode(bytes)
            try replace(doc, recovered: true)
            journal.accept(bytes)
        } catch {
            self.error = "Couldn’t restore the previous file. It is still available at \(recoveryURL.path). \(error.localizedDescription)"
        }
    }

    private func backup() {
        do {
            if !isDirty { try journal.clear(); return }
            if let name = try journal.write(project) {
                message = "Previous recovery preserved at \(name)"
            }
        } catch { self.error = "Recovery write failed. Save a separate copy. \(error.localizedDescription)" }
    }
}

extension StudioStore {
    private func needsRebuild(_ document: Project) throws -> Bool {
        guard document.parts.contains(where:\.requiresKernel) else { return false }
        try document.validate()
        let plan = try SolidPlan.make(document,frames:document.resolvedFrames())
        return plan != scene.cache?.plan
    }

    private func regenerate(_ document: Project, title: String, completion: @escaping @MainActor (Scene) -> Void) {
        let generation = UUID(), previous = scene, base = project
        currentJob = generation
        busy = title
        let task = Task.detached(priority:.userInitiated) {
            try Task.checkCancellation()
            return try Scene.evaluate(document, previous:previous)
        }
        job = task
        Task { @MainActor [weak self] in
            let result = await task.result
            guard let self, self.currentJob == generation else { return }
            self.busy = nil
            self.currentJob = nil
            self.job = nil
            guard self.project == base else { return }
            switch result {
            case .success(let geometry): completion(geometry)
            case .failure(let error): self.error = error.localizedDescription
            }
        }
    }

    func cancelRebuild() {
        job?.cancel()
        exportJob?.cancel()
        exportJob = nil
        currentJob = nil
        busy = nil
        job = nil
        message = "Cancelled · project unchanged"
    }

    func present(_ doc: Project, url: URL?) throws {
        guard busy == nil else { throw StudioError("Finish or cancel the current operation before opening another project.") }
        try require(SolidKernel.available || !doc.parts.contains(where:\.requiresKernel),SolidKernel.missing)
        if try needsRebuild(doc) {
            regenerate(doc,title:"Opening solid model") { [weak self] model in
                do { try self?.replace(doc,url:url,evaluated:model) }
                catch { self?.error = error.localizedDescription }
            }
        } else { try replace(doc,url:url) }
    }

    func openFeature(_ feature: Feature? = nil, form: Bool = false) {
        guard let p = selected, p.kind != .truss else { return }
        featureTarget = p
        editingForm = form
        featureEditing = feature
        sheet = .feature
    }

    func editForm(_ form: Form, id: UUID) {
        editPart("Set " + form.kind.label, id:id) { $0.form = form.kind == .extrude ? nil : form }
    }

    func applyFeature(_ feature: Feature, to id: UUID) {
        transact("Apply " + feature.kind.label) { next in
            guard let index = next.project.parts.firstIndex(where:{ $0.id == id }) else { throw StudioError("Select a component.") }
            try require(!next.project.parts[index].locked, "Unlock this component first.")
            if let match = next.project.parts[index].stack.firstIndex(where: { $0.id == feature.id }) {
                next.project.parts[index].stack[match] = feature
            } else { next.project.parts[index].stack.append(feature) }
            if let tool = feature.operand, !feature.suppressed,
               let j = next.project.parts.firstIndex(where:{ $0.id == tool }) {
                next.project.parts[j].hidden = true
            }
            next.selected = id
        }
    }
}

extension StudioStore {
    private func transition(from old: Workspace) {
        finish()
        exitIsolation()
        pointer = .select
        playing = false
        phase = 1
        if old == .assembly {
            explode = 0
            display.cut = nil
        }
        if old == .contacts { clearInspection() }
        if old == .matrix { lab.clear() }
        if old == .simulation || old == .contacts {
            camera = formerCamera
            display = formerDisplay
            studyScene = nil
        }
        if workspace == .assembly || workspace == .documentation { showInspector = true }
        if [.optimize,.experiment,.parameters,.contacts,.cases,.matrix].contains(workspace) {
            showInspector = true
        }
        if workspace == .matrix { lab.prepare(project,scene) }
        if workspace == .contacts {
            formerCamera = camera
            formerDisplay = display
            display = DisplaySettings(mode:.solid,grid:true,dimensions:false)
            fit()
        }
        if studying {
            formerCamera = camera
            formerDisplay = display
            display = DisplaySettings(mode:.solid,grid:true,dimensions:false)
            showShelf = true
            showInspector = true
            refreshStudy()
            fitStudy()
        }
        message = nil
    }

    func fitStudy() {
        guard studying else { return }
        if study.problem == nil || selected?.kind == .truss {
            camera = Camera(angles:selected?.kind == .truss ? V2(0.12,0.12) : V2(0.40,0.23))
            fit()
            camera.zoom = 0.91
        } else { fit() }
    }

    func refreshStudy() {
        let old = beam?.input
        study = Study(part:selected)
        if old != beam?.input || draftSpecimen != selection {
            readingDraft = ReadingDraft()
            draftSpecimen = selection
        }
        if let t = selected?.truss {
            jointIndex = jointIndex.clamped(0,max(0,t.nodes.count-1))
            memberIndex = memberIndex.clamped(0,max(0,t.bars.count-1))
        }
        if !study.fields.contains(field) { field = .stress }
        if study.problem != nil || study.maxMotion == 0 { playing = false; phase = 1 }
        if study.gain < 1 { actualScale = false }
        refreshField()
    }

    func refreshField() {
        guard studying, let p = selected else { studyScene = nil; return }
        if study.problem == nil {
            do { studyScene = try study.scene(part:p,field:field,factor:gain) }
            catch { study = .none(error.localizedDescription); studyScene = nil; playing = false }
        } else if let source = body, p.kind == .truss {
            var shown = p
            shown.hidden = false
            studyScene = Scene(bodies:[Body(part:shown,geometry:source.geometry,frame:Frame())])
        } else { studyScene = nil }
    }

    func animateFrame(_ amount: Double) {
        phase = amount.clamped(0,1)
        refreshField()
    }

    func setLoad(_ title: String, id: UUID, key: String? = nil, _ change: (inout BeamCase) -> Void) {
        editPart(title,key:key,id:id) { part in
            var load = part.load ?? BeamCase()
            change(&load)
            part.load = load
        }
    }

    func updateTruss(_ title: String, id: UUID, _ change: (inout Truss) throws -> Void) {
        editPart(title,id:id) { part in
            guard var t = part.truss else { throw StudioError("Select a truss.") }
            try change(&t)
            part.truss = t
        }
    }
}

enum AssemblyTab: String, CaseIterable, Identifiable {
    case joints = "Joints", pattern = "Pattern", inspect = "Inspect"
    var id: Self { self }
}

extension StudioStore {
    private func refreshAssembly() {
        explodedScene = explode > 0 && workspace == .assembly ? scene.exploded(explode) : nil
        refreshSlice()
    }
    func refreshSlice() {
        slice = display.cut.map { Slice.section(displayed,cut:$0) }
        measures = []
    }

    func setJoint(_ connection: Joint?, keepingWorld: Bool) {
        guard let p = selected, let old = scene.frames[p.id] else { return }
        editPart(connection == nil ? "Detach component" : "Attach component",id:p.id) { target in
            target.joint = connection
            target.pose = keepingWorld ? try project.localPose(target,world:old,frames:scene.frames) : Pose()
        }
    }

    func setWorld(_ world: Frame, id: UUID, key: String? = nil) {
        editPart("Transform component",key:key,id:id) { p in
            p.pose = try project.localPose(p,world:world,frames:scene.frames)
        }
    }

    func moveWorld(_ origin: V3, key: String? = nil) {
        guard let id = selection, var f = scene.frames[id] else { return }
        f.origin = snap ? (origin/snapStep).rounded(.toNearestOrAwayFromZero)*snapStep : origin
        setWorld(f,id:id,key:key)
    }

    func align(to id: UUID, axis: Axis, mode: AlignMode) {
        guard let source = body else { error = "Select a part to align."; return }
        let match = BoundsMatch(source:source.part.id,target:id,axis:axis,mode:mode)
        editPart("Align bounds",id:source.part.id,verify:match.verify) { part in
            var world = source.frame
            let offset = try match.offset(in:scene)
            guard abs(offset)>1e-12 else { return }
            world.origin[axis.index] += offset
            part.pose = try project.localPose(part,world:world,frames:scene.frames)
        }
    }

    func setExplode(_ value: Double) {
        pointer = .select
        explode = value.clamped(0,2.0)
        fit()
    }

    func toggleSection() {
        display.cut = display.cut == nil ? CutPlane() : nil
    }
}

enum Exploration: String, Identifiable, CaseIterable {
    case search = "Search", compare = "Compare", sensitivity = "Sensitivity", challenge = "Challenge"
    var id: Self { self }
    var icon: String {
        switch self {
        case .search: "chart.dots.scatter"
        case .compare: "rectangle.split.3x1"
        case .sensitivity: "slider.horizontal.3"
        case .challenge: "flag.checkered"
        }
    }
}

struct SearchKey: Equatable, Sendable {
    var input: BeamInput
    var spec: SearchSpec
}

extension StudioStore {
    var beam: BeamSolution? {
        if case .beam(let b) = study { return b }
        return nil
    }

    var searchKey: SearchKey? {
        guard workspace == .optimize, let b = beam else { return nil }
        switch exploration {
        case .challenge: return SearchKey(input:challenge.input,spec:challenge.spec)
        case .search: return SearchKey(input:b.input,spec:project.searchSpec)
        default: return nil
        }
    }

    var currentSweep: Sweep? {
        guard let key = searchKey, let searchResult, key.input == searchResult.input, key.spec == searchResult.spec else { return nil }
        return searchResult
    }

    var candidate: Candidate? {
        guard let result = currentSweep else { return nil }
        if let candidateID, result.candidates.indices.contains(candidateID) { return result.candidates[candidateID] }
        return result.best ?? result.candidates.first
    }

    func runSearch(_ key: SearchKey?) async {
        searchError = nil
        candidateID = nil
        guard let key else { searchResult = nil; return }
        if currentSweep != nil { return }
        searchResult = nil
        let task = Task.detached(priority:.userInitiated) { try Sweep(key.input,key.spec) }
        do {
            let sweep = try await withTaskCancellationHandler(operation:{ try await task.value },onCancel:{ task.cancel() })
            if !Task.isCancelled && key == searchKey {
                searchResult = sweep
                candidateID = sweep.best?.id ?? sweep.candidates.first?.id
                focusFeasible = sweep.feasibleCount > 0
            }
        } catch {
            if !Task.isCancelled && key == searchKey { searchError = error.localizedDescription }
        }
    }

    func configureSearch(_ change: (inout SearchSpec) -> Void) {
        transact("Update search") { state in
            var options = state.project.searchSpec
            change(&options)
            state.project.settings = options
        }
    }

    func saveVariant(_ b: BeamInput, challenge: Challenge? = nil) {
        let title = (challenge?.rawValue ?? "Variant") + " " + String(project.variants.count+1)
        transact("Save " + title) { state in
            try require(!state.project.variants.contains { $0.input == b && $0.challenge == challenge },"This variant is already saved.")
            state.project.variants.append(Variant(name:title,input:b,challenge:challenge))
        }
    }

    func applyVariant(_ input: BeamInput) {
        guard selected?.canStudyBeam == true else { error = "Select an unmodified beam first."; return }
        editPart("Apply beam design") { part in
            part.size = input.size
            part.material = input.material
            part.load = input.load
        }
    }

    /// Address the plotted designs in stable enumeration order, independently of Pareto order.
    var plottedIDs: [Int] {
        guard let s = currentSweep else { return [] }
        if focusFeasible && s.feasibleCount>0 { return s.candidates.compactMap { $0.feasible ? $0.id : nil } }
        return Array(s.candidates.indices)
    }

    func choosePlotted(_ position:Double) {
        let ids = plottedIDs
        guard let row = Int(exactly:position),row>=1,row<=ids.count else {
            if !ids.isEmpty { error = "Enter a whole plot point number from 1 to \(ids.count)." }
            return
        }
        candidateID = ids[row-1]
    }

    func frontierStep(_ diff: Int) {
        guard let result = currentSweep, !result.frontier.isEmpty else { return }
        if let i = candidateID.flatMap({ result.frontier.firstIndex(of:$0) }) {
            candidateID = result.frontier[(i+diff).clamped(0,result.frontier.count-1)]
        } else { candidateID = diff < 0 ? result.frontier.last : result.frontier.first }
    }
}

extension StudioStore {
    var notebook: [Reading] { project.readings.filter { $0.source == notebookSource } }
    var currentReading: Reading? {
        let group = notebook
        return group.first(where:{ $0.id == selectedReading }) ?? group.last
    }
    var readingIndex: Int {
        notebook.firstIndex(where: { $0.id == selectedReading }) ?? max(0,notebook.count-1)
    }
    func selectReading(_ index:Int) {
        let group = notebook
        guard !group.isEmpty else { selectedReading = nil; return }
        selectedReading = group[index.clamped(0,group.count-1)].id
    }
    func readingPreview() throws -> Reading {
        guard let beam, let specimen = selected else { throw StudioError("Select a uniform beam to take a reading.") }
        return try readingDraft.reading(for:beam.input,specimen:specimen.name,
            index:1+project.readings.filter { $0.source == .manual }.count)
    }
    func record(_ item:Reading, expected:UUID?) {
        guard item.source == .manual, selected?.id == expected, item.input == beam?.input, item.specimen == selected?.name else {
            error = "The selected specimen or load case changed. Check the prediction and enter this reading again."
            return
        }
        if transact("Record manual reading", { $0.project.readings.append(item) }) {
            selectedReading = item.id
            notebookSource = .manual
            readingDraft.raw = ""
            readingDraft.name = ""
        }
    }
    func simulateReadings() {
        guard let beam, let specimen = selected else { error = "Select a beam to simulate."; return }
        do {
            let trials = try Reading.demonstration(beam.input,specimen:specimen.name)
            if transact("Add simulated readings", { $0.project.readings += trials }) {
                notebookSource = .simulated
                selectedReading = trials.last?.id
            }
        } catch { self.error = error.localizedDescription }
    }
    func removeReading(_ id:UUID) {
        let previous = readingIndex
        if transact("Remove reading", { $0.project.readings.removeAll { $0.id == id } }) {
            selectReading(previous)
        }
    }
}

extension StudioStore {
    var output:OutputSnapshot {
        OutputSnapshot(project:project,scene:scene,selected:selection,scope:outputScope)
    }
    func annotate(_ text:String) {
        transact("Edit project annotation",key:"project.note") { $0.project.note = text }
    }

    private func validateDestination(_ target:URL, for kind:ExportKind) throws {
        try validateOutput(target,extension:kind.type)
    }
    func validateOutput(_ target:URL,extension ext:String) throws {
        try ProjectFile.validateDestination(target)
        try require(target.isFileURL && target.pathExtension.lowercased()==ext &&
                    !ProjectFile.sameLocation(target,fileURL) && !ProjectFile.sameLocation(target,journal.url),
                    "Choose a separate local .\(ext) file.")
    }

    /// The file is replaced only when generation has succeeded and the request is still current.
    func requestExport(_ kind:ExportKind,to target:URL) {
        guard busy == nil else { return }
        finish()
        do { try validateDestination(target,for:kind) }
        catch { self.error = error.localizedDescription; return }
        let frozen = output
        if let problem = frozen.issue(kind) { error = problem; return }
        let token = UUID()
        currentJob = token
        busy = "Preparing "+kind.rawValue.lowercased()
        let task = Task.detached(priority:.userInitiated) { try frozen.generate(kind) }
        exportJob = task
        Task { @MainActor [weak self] in
            let result = await task.result
            guard let self, self.currentJob == token else { return }
            self.currentJob = nil
            self.busy = nil
            self.exportJob = nil
            do {
                let data = try result.get()
                try self.validateDestination(target,for:kind)
                try data.write(to:target,options:.atomic)
                self.message = "Exported "+target.lastPathComponent
            } catch { self.error = error.localizedDescription }
        }
    }
}

extension StudioStore {
    func beginExercise(_ project:Project, in mode:Workspace) throws {
        try replace(project)
        workspace = mode
        if mode == .optimize { exploration = .compare }
        if mode == .simulation { field = selected?.kind == .truss ? .force : .displacement }
        showTree = true
        showInspector = true
        message = "Lesson project · Save As to keep a copy"
    }
}
