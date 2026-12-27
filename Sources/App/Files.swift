import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let legacyProject = UTType(importedAs: "studio.structura.project", conformingTo: .json)
    static let spanvyr = UTType(exportedAs: "ai.ikarus.spanvyr.project", conformingTo: .json)
}

extension StudioStore {
    /// Ending a field edit can start a kernel rebuild. Never save the prior
    /// solid or ask to discard changes while the final edit is still pending.
    private func endFileEdit() -> Bool {
        guard busy == nil else { return false }
        if let window = NSApp.keyWindow, !window.makeFirstResponder(nil) { return false }
        if busy != nil {
            error = "The last edit is rebuilding the model. Try the file command again when it finishes."
            return false
        }
        return error == nil
    }

    @discardableResult func saveProject(as copy: Bool = false) -> Bool {
        guard endFileEdit() else { return false }
        var target = fileURL
        if copy || target?.pathExtension.lowercased() != "spanvyr" {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.spanvyr]
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = safeName + ".spanvyr"
            panel.title = "Save SPANVYR project"
            guard panel.runModal() == .OK else { return false }
            target = panel.url
        }
        guard let target else { return false }
        do { try save(to: target); return true }
        catch { self.error = error.localizedDescription; return false }
    }
    var safeName: String {
        let clean = project.title.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-")
        return clean.first == "." ? "Studio " + clean : clean
    }

    private func confirmReplacement() -> Bool {
        guard endFileEdit() else { return false }
        guard isDirty else { return true }
        let alert = NSAlert()
        alert.messageText = "Save changes to “\(project.title)”?"
        alert.informativeText = "Discarding changes removes the recovery copy for the current project."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Discard Changes")
        switch alert.runModal() {
        case .alertFirstButtonReturn: return saveProject()
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    func chooseProject() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.spanvyr, .legacyProject, .json]
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { loadProject(url) }
    }

    func loadProject(_ url: URL) {
        do {
            try open(url,approving:confirmReplacement)
        } catch { self.error = error.localizedDescription }
    }

    func newProject(_ example: Example) {
        guard confirmReplacement() else { return }
        do { try present(example.project(),url:nil) }
        catch { self.error = error.localizedDescription }
    }
}

extension StudioStore {
    func saveArtifact(_ label:String,_ ext:String,generate:() throws -> Data) {
        guard endFileEdit() else { return }
        finish()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension:ext) ?? .data]
        panel.canCreateDirectories = true
        panel.title = "Save "+label
        panel.nameFieldStringValue = safeName+" - "+label+"."+ext
        guard panel.runModal() == .OK, let target = panel.url else { return }
        do {
            try validateOutput(target,extension:ext)
            let data = try generate()
            try validateOutput(target,extension:ext)
            try data.write(to:target,options:.atomic)
            message = "Saved "+target.lastPathComponent
        } catch { self.error = error.localizedDescription }
    }

    func viewportPNG(size:V2,dark:Bool) throws -> Data {
        try require(!displayed.visible.isEmpty && size.x > 0 && size.y > 0,"Show a model before saving a view.")
        let scale = 2000 / max(size.x,size.y)
        let image = try MetalEngine().image(scene:displayed,selection:nil,camera:camera,config:display,dark:dark,
                                            size:(size*scale).rounded(.toNearestOrAwayFromZero))
        guard let bytes = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:]) else {
            throw StudioError("Cannot encode the rendered image.")
        }
        return bytes
    }

    func saveCaseReport(_ format:String) {
        saveArtifact("Load cases",format) {
            guard let p = selected else { throw StudioError("Select a beam first.") }
            let envelope = try LoadEnvelope(p), revision = try project.revision
            if format == "pdf" { return try StudyPages.make(project.title,revision) { try $0.cases(envelope) } }
            return try format == "csv" ? envelope.csv(revision) : jsonBytes(envelope.report(revision))
        }
    }
    func saveStudy(_ format:String) {
        saveArtifact("Design study",format) {
            guard let result = lab.result, result.source == project, result.plan == lab.plan else {
                throw StudioError("Run the design study for this revision and plan first.")
            }
            if format == "pdf" { return try StudyPages.make(project.title,result.revision) { try $0.study(result) } }
            return try format == "csv" ? result.csv() : jsonBytes(result)
        }
    }
    func saveInspection(_ format:String) {
        saveArtifact("Interference",format) {
            guard let inspected, inspected.options == inspectionOptions, inspected.revision == (try project.revision) else {
                throw StudioError("Run an inspection for the current revision.")
            }
            if format == "pdf" { return try StudyPages.make(project.title,inspected.revision) { try $0.inspection(inspected) } }
            return try format == "csv" ? inspected.csv() : jsonBytes(inspected)
        }
    }

    func exportFile(_ kind:ExportKind) {
        guard endFileEdit() else { return }
        if let message = output.issue(kind) { error = message; return }
        let panel = NSSavePanel()
        let type:UTType = kind.type == "pdf" ? .pdf : (kind.type == "csv" ? .commaSeparatedText : (UTType(filenameExtension:kind.type) ?? .data))
        panel.allowedContentTypes = [type]
        panel.canCreateDirectories = true
        panel.title = "Export "+kind.title
        let name = kind.geometric && outputScope == .component ? output.subject : safeName
        let clean = name.components(separatedBy:CharacterSet(charactersIn:"/\\:")).joined(separator:"-")
        panel.nameFieldStringValue = (clean.first=="." ? "Studio " : "") + clean + " - " + kind.rawValue + "." + kind.type
        if panel.runModal() == .OK, let target = panel.url { requestExport(kind,to:target) }
    }
}

extension StudioStore {
    func openExercise(_ project:Project, in mode:Workspace) {
        sheet = nil
        Task { @MainActor [weak self] in
            try? await Task.sleep(for:.milliseconds(275))
            guard let self, self.busy == nil, self.confirmReplacement() else { return }
            do { try self.beginExercise(project,in:mode) }
            catch { self.error = error.localizedDescription }
        }
    }
}
