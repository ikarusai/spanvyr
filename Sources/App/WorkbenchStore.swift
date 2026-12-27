import Foundation
import Observation

func consoleLines(_ log:[String],_ query:String) -> [String] {
    let term = query.trimmingCharacters(in:.whitespacesAndNewlines)
    return log.reversed().filter { term.isEmpty || $0.localizedCaseInsensitiveContains(term) }
}

@MainActor @Observable final class DesignLab {
    var plan = DesignPlan() { didSet { if plan != oldValue { clear() } } }
    var selected:Int?
    var metric:String?
    var passingOnly = false
    private(set) var completed = 0
    private(set) var total = 0
    private(set) var result:DesignStudy?
    private(set) var problem:String?
    private(set) var token:UUID?
    @ObservationIgnored private var job:Task<DesignStudy,Error>?
    var active:DesignPoint? {
        guard let selected, let result, result.points.indices.contains(selected) else { return nil }
        return result.points[selected]
    }
    var running:Bool { token != nil }
    func prepare(_ project:Project,_ scene:Scene) {
        clear()
        plan = DesignPlan(minimum_mm:scene.production.count > 1 ? 0 : nil)
        metric = project.requirements?.first(where:{ $0.metric == .caseTravel })?.id
        if let book = project.parameters, book.presets.isEmpty {
            choose(book.variables.first { $0.literal != nil })
        }
    }
    func choose(_ variable:DesignVariable?) {
        var next = plan
        next.parameter = variable?.name
        if let value = variable?.literal {
            let delta = value == 0 ? 1 : abs(value)*0.1
            next.lower = max(-1e12,value-delta)
            next.upper = min(1e12,value+delta)
        }
        plan = next
    }
    func clear() {
        job?.cancel()
        job = nil
        token = nil
        completed = 0
        total = 0
        result = nil
        problem = nil
        selected = nil
        passingOnly = false
    }
    func run(_ project:Project,_ scene:Scene) {
        clear()
        do { total = try plan.points(project.parameters ?? ParameterBook()).count }
        catch { problem = error.localizedDescription; return }
        let id = UUID(), settings = plan
        token = id
        let progress:@Sendable (Int,Int) -> Void = { [weak self] n,_ in
            Task { @MainActor in
                if let self, self.token == id { self.completed = max(self.completed,n) }
            }
        }
        let worker = Task.detached(priority:.userInitiated) {
            try DesignStudy(project,scene,plan:settings,progress:progress)
        }
        job = worker
        Task { @MainActor [weak self] in
            let reply = await worker.result
            guard let self, self.token == id else { return }
            self.job = nil
            self.token = nil
            do {
                let design = try reply.get()
                self.result = design
                self.completed = design.points.count
                self.selected = design.bestIndex ?? design.points.first?.id
            } catch { self.problem = error.localizedDescription }
        }
    }
}

enum PartFilter: String, CaseIterable, Identifiable {
    case all = "All components", visible = "Visible", hidden = "Hidden", locked = "Locked"
    case linked = "Linked dimensions", beams = "Study beams"
    var id:Self { self }
    func includes(_ p:Part,in project:Project) -> Bool {
        switch self {
        case .all: true
        case .visible: !p.hidden
        case .hidden: p.hidden
        case .locked: p.locked
        case .linked: project.parameters?.links.contains { $0.part == p.id } == true
        case .beams: p.canStudyBeam
        }
    }
}

extension StudioStore {
    func applyDesignPoint() {
        guard let study = lab.result, let index = lab.selected else { return }
        if transact("Apply study design",{ next in
            next.project = try study.applying(index,to:next.project)
        }) {
            workspace = .verify
            if busy == nil { fit() }
        }
    }
    var filteredParts:[Part] {
        let term = search.trimmingCharacters(in:.whitespacesAndNewlines)
        return project.parts.filter { p in
            partFilter.includes(p,in:project) && (term.isEmpty || [p.name,p.group,p.kind.title,p.material.name].contains {
                $0.localizedCaseInsensitiveContains(term)
            })
        }
    }

    var canIsolate:Bool { [.design,.code,.parameters].contains(workspace) && selected?.hidden == false }
    func toggleIsolation() {
        if isolation != nil { exitIsolation(); return }
        guard canIsolate else { return }
        returnCamera = camera
        refreshIsolation()
        fit()
    }
    func refreshIsolation() {
        var isolated = scene
        isolated.generation = UUID()
        isolated.bodies = scene.bodies.filter { $0.part.id == selection }
        isolation = isolated
        refreshSlice()
    }
    func exitIsolation() {
        guard isolation != nil else { return }
        isolation = nil
        if let returnCamera { camera = returnCamera }
        returnCamera = nil
        refreshSlice()
    }

    var savedViews:[SavedView] { project.views ?? [] }
    var nextViewName:String {
        var n = 1
        while savedViews.contains(where:{ $0.name == "View \(n)" }) { n += 1 }
        return "View \(n)"
    }
    @discardableResult func saveView(_ name:String,replacing:Bool = false) -> Bool {
        let key = name.trimmingCharacters(in:.whitespacesAndNewlines)
        let view = SavedView(name:key,camera:camera)
        return transact(replacing ? "Update view" : "Save view") { next in
            var views = next.project.views ?? []
            if replacing {
                guard let n = views.firstIndex(where:{ $0.name == key }) else { throw StudioError("Select a saved view.") }
                views[n] = view
            } else { views.append(view) }
            next.project.views = views
        }
    }
    func deleteView(_ name:String) {
        transact("Remove view") { next in
            next.project.views?.removeAll { $0.name == name }
            if next.project.views?.isEmpty == true { next.project.views = nil }
        }
    }
    func restoreView(_ view:SavedView) {
        exitIsolation()
        camera = view.camera
        message = "View · "+view.name
    }

    var book:ParameterBook { project.parameters ?? ParameterBook() }
    @discardableResult func updateBook(_ title:String,_ change:(inout ParameterBook) throws -> Void) -> Bool {
        transact(title) { next in
            var candidate = next.project.parameters ?? ParameterBook()
            try change(&candidate)
            next.project = try next.project.applying(candidate)
        }
    }
    func setVariable(_ name:String,_ expression:String) {
        updateBook("Edit "+name) { b in
            guard let i = b.variables.firstIndex(where:{ $0.name == name }) else { throw StudioError("Select a current parameter.") }
            b.variables[i].expression = expression
        }
    }
    func applyPreset(_ name:String) {
        if updateBook("Configuration · "+name,{ try $0.restore(name) }), busy == nil { fit() }
    }
    /// Shared by the live editor and the file import path. Surface linkage
    /// diagnostics without interrupting typing or installing partial geometry.
    func applyingCode(_ text:String,to current:Part) throws -> Part {
        let next = try ParameterCode.applying(text,to:current)
        if let book = project.parameters {
            try book.verify(project.parts.map { $0.id == current.id ? next : $0 })
        }
        return next
    }

    var selectedLoad:NamedLoad? {
        guard let p = selected, p.canStudyBeam else { return nil }
        return p.scenarios.first { $0.name == activeCase } ?? NamedLoad(name:NamedLoad.baseName,load:p.load ?? BeamCase())
    }
    func updateLoad(_ name:String,_ change:(inout NamedLoad) -> Void) {
        guard var value = selectedLoad, value.name == name, let part = selected else { return }
        change(&value)
        if editPart("Edit load · "+name,id:part.id,{ p in
            if name == NamedLoad.baseName {
                try require(value.name == name && value.factor == 1,"Use an additional case to apply factors.")
                p.load = value.load
            } else {
                guard let i = p.scenarios.firstIndex(where:{ $0.name == name }) else { throw StudioError("Select an existing case.") }
                p.scenarios[i] = value
            }
        }) { activeCase = value.name }
    }
    func addCase() {
        guard let part = selected, var next = selectedLoad else { return }
        var n = 1
        while part.scenarios.contains(where:{ $0.name == "Case \(n)" }) { n += 1 }
        next.name = "Case \(n)"
        if editPart("Duplicate load case",id:part.id,{ $0.scenarios.append(next) }) { activeCase = next.name }
    }
    func deleteCase(_ name:String) {
        editPart("Delete load case") { $0.scenarios.removeAll { $0.name == name } }
    }
    func showCaseInStudy() {
        guard let c = selectedLoad else { return }
        if c.name != NamedLoad.baseName && !editPart("Promote "+c.name,{ try $0.promoteCase(c.name) }) { return }
        activeCase = NamedLoad.baseName
        workspace = .simulation
    }

    var activePair:FitPair? {
        guard let pairID else { return nil }
        return inspected?.pairs.first { $0.id == pairID }
    }
    func clearInspection() {
        inspectionTask?.cancel()
        inspectionTask = nil
        inspectionID = nil
        inspectionScene = nil
        inspectionProblem = nil
        inspected = nil
        if pairOnly && workspace == .contacts { fit() }
        pairID = nil
        pairOnly = false
    }
    func selectPair(_ pair:FitPair?,isolate:Bool = false) {
        guard let report = inspected else { return }
        let reframe = pairOnly || isolate
        pairID = pair?.id
        pairOnly = pair != nil && isolate
        inspectionScene = report.highlighted(scene,pair:pair,isolated:pairOnly)
        refreshSlice()
        if reframe { fit() }
    }
    func inspectFit() {
        guard workspace == .contacts, busy == nil else { return }
        clearInspection()
        let token = UUID(), source = project, model = scene, options = inspectionOptions
        inspectionID = token
        let task = Task.detached(priority:.userInitiated) { try FitAudit(source,model,options:options) }
        inspectionTask = task
        Task { @MainActor [weak self] in
            let result = await task.result
            guard let self, self.inspectionID == token else { return }
            self.inspectionTask = nil
            self.inspectionID = nil
            guard self.workspace == .contacts, self.scene.generation == model.generation,
                  self.inspectionOptions == options else { return }
            do {
                let report = try result.get()
                self.inspected = report
                self.selectPair(report.pairs.first(where:{ $0.fails || $0.kind == .unknown }))
                self.fit()
                self.record("Interference · "+report.status+" · \(report.pairs.count) pairs · \(report.overlaps) overlaps · \(report.unsupported) unsupported")
            } catch {
                self.inspectionProblem = error.localizedDescription
                self.record("Inspection · "+error.localizedDescription)
            }
        }
    }
}
