import Foundation

/// Reads one tracked file, never checks out a revision or starts a pager.
struct GitFile: Sendable {
    let file:URL
    let commits:[String]
    let status:String
    static func read(_ file:URL,_ args:[String],cap:Int = ProjectFile.maxBytes) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath:"/usr/bin/git")
        process.currentDirectoryURL = file.deletingLastPathComponent()
        process.environment = ["PATH":"/usr/bin:/bin","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
                               "GIT_NO_REPLACE_OBJECTS":"1","GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0","GIT_ALLOW_PROTOCOL":"","GIT_NO_LAZY_FETCH":"1"]
        process.arguments = ["--no-pager","--literal-pathspecs","-c","core.fsmonitor=false","-c","core.hooksPath=/dev/null","-c","log.showSignature=false","-c","log.showNotes=false","-c","core.pager=cat","-c","maintenance.auto=false"] + args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        try process.run()
        let watchdog = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline:.now()+8,execute:watchdog)
        defer { watchdog.cancel() }
        let data = pipe.fileHandleForReading.readData(ofLength:cap+1)
        if data.count > cap { process.terminate(); pipe.fileHandleForReading.closeFile() }
        process.waitUntilExit()
        try require(data.count <= cap && process.terminationStatus == 0,"Cannot read this local Git revision. Save the project in a Git checkout first.")
        return data
    }
    init(_ file:URL) throws {
        self.file = file
        let saved = try ProjectFile.readBytes(file)
        let path = file.lastPathComponent
        let bytes = try Self.read(file,["log","-24","--format=%H","--",path],cap:2048)
        commits = String(decoding:bytes,as:UTF8.self).split(separator:"\n").map(String.init)
        let head = try? Self.read(file,["cat-file","blob","HEAD:./"+path])
        let index = try? Self.read(file,["cat-file","blob",":./"+path])
        if index == nil { status = head == nil ? "Untracked" : "Deleted from index" }
        else {
            let changes = [head != index ? "Staged" : "", index != saved ? "Modified" : ""].filter { !$0.isEmpty }
            status = changes.isEmpty ? "Clean" : changes.joined(separator:" · ")
        }
    }
    func project(at hash:String) throws -> Project {
        try require(commits.contains(hash) && hash.allSatisfy(\.isHexDigit),"Choose a listed revision.")
        return try ProjectFile.decode(Self.read(file,["cat-file","blob",hash+":./"+file.lastPathComponent]))
    }
}

struct RevisionDiff: Sendable {
    struct Row: Identifiable, Sendable {
        let id:UUID
        let name, change:String
        let details:[String]
    }
    let rows:[Row]
    let before,after:Scene
    init(_ old:Project,_ current:Project,_ live:Scene) throws {
        let previous = try Scene.evaluate(old,previous:live)
        var result = [Row]()
        let ids = old.parts.map(\.id)+current.parts.filter { old.part($0.id) == nil }.map(\.id)
        for key in ids {
            let a = old.part(key), b = current.part(key)
            let moved = previous.frames[key] != live.frames[key]
            let changedSolid = previous.cache?.plan != live.cache?.plan && b?.requiresKernel == true &&
                previous.body(key)?.geometry.mesh != live.body(key)?.geometry.mesh
            if a == b && !moved && !changedSolid { continue }
            var details = [String]()
            if let a, let b {
                let lhs = Dictionary(uniqueKeysWithValues:ParameterCode.fields(a))
                let rhs = Dictionary(uniqueKeysWithValues:ParameterCode.fields(b))
                for label in Set(lhs.keys).union(rhs.keys).sorted() where lhs[label] != rhs[label] {
                    details.append(label+"  "+(lhs[label].map(entryLabel) ?? "—")+" → "+(rhs[label].map(entryLabel) ?? "—"))
                }
                if a.size.profile != b.size.profile { details.append(a.size.profile.name+" → "+b.size.profile.name) }
                if a.material != b.material { details.append("Material · "+a.material.name+" → "+b.material.name) }
                if moved || a.joint != b.joint { details.append("Placement or parent changed") }
                if a.pattern != b.pattern { details.append("Pattern changed") }
                if a.scenarios != b.scenarios {
                    let oldCases = a.scenarios, newCases = b.scenarios
                    for item in oldCases where !newCases.contains(where:{ $0.name == item.name }) {
                        details.append("− Load case · "+item.name)
                    }
                    for item in newCases where !oldCases.contains(item) {
                        let label = oldCases.contains(where:{ $0.name == item.name }) ? "Δ " : "+ "
                        details.append(label+"Load case · "+item.name+" · "+entryLabel(item.factor)+"×")
                    }
                }
                if a.sketch != b.sketch || a.form != b.form { details.append("Profile construction changed") }
                if a.stack.map(\.id) != b.stack.map(\.id) { details.append("Feature list or order changed") }
                for feature in a.stack where !b.stack.contains(where:{ $0.id == feature.id }) { details.append("− "+feature.kind.label) }
                for feature in b.stack {
                    let prior = a.stack.first { $0.id == feature.id }
                    if prior != feature { details.append((prior == nil ? "+ " : "Δ ")+feature.kind.label+" · "+(prior.map { $0.summary+" → " } ?? "")+feature.summary) }
                }
                if changedSolid { details.append("Regenerated solid changed") }
                if a.canStudyBeam && b.canStudyBeam {
                    if (a.load ?? BeamCase()) == (b.load ?? BeamCase()) && a.size.length == b.size.length,
                       case .beam(let x) = Study(part:a), case .beam(let y) = Study(part:b) {
                        details.append("Same span and loading · peak "+millimetres(x.peakDisplacement,places:5)+" → "+millimetres(y.peakDisplacement,places:5))
                        details.append("Mass "+massLabel(x.mass)+" → "+massLabel(y.mass))
                        details += Array(Set(x.warnings+y.warnings)).sorted()
                    } else { details.append("Different span or load case · results excluded") }
                }
            }
            result.append(Row(id:key,name:b?.name ?? a?.name ?? "",change:a == nil ? "Added" : b == nil ? "Removed" : "Changed",details:details))
        }
        let changes = Dictionary(uniqueKeysWithValues:result.map { ($0.id,$0.change) })
        func marked(_ scene:Scene) -> Scene {
            var copy = scene
            copy.generation = UUID()
            copy.bodies = scene.production.map { source in
                var part = source.part
                part.hidden = false
                switch changes[part.id] {
                case "Added": part.finish = .teal
                case "Removed": part.finish = .coral
                case "Changed": part.finish = .cobalt
                default: part.finish = .titanium
                }
                return Body(part:part,geometry:source.geometry,frame:source.frame,instance:source.instance)
            }
            return copy
        }
        rows = result
        before = marked(previous)
        after = marked(live)
    }
}
