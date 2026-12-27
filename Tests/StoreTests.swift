import Foundation

extension Checks {
    @MainActor mutating func storeTests() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        try recoveryIsolationTests(under:dir)
        let recovery = dir.appendingPathComponent("recovery/doc.spanvyr"), file = dir.appendingPathComponent("rig.spanvyr")
        let store = StudioStore(recovery: recovery)
        store.recoverIfNeeded()
        let original = store.project
        check(Workspace.modes == [.design,.code,.simulation,.verify,.documentation],"IDE mode order")
        check(Workspace.assembly.primary == .design && Workspace.experiment.primary == .verify && Workspace.optimize.primary == .verify,"secondary navigation")
        for mode in Workspace.modes { store.workspace = mode; check(store.project == original && store.selection == original.parts.first?.id,"mode preserves fixture") }
        store.workspace = .design
        var sample = try checked(store.body)
        sample.frame = Frame(basis:Axis.z.rotation(.pi/2),origin:V3(0.015,0.020,0.030))
        let minus = try Landmark.datum(.left).point(on:sample)
        let plus = try Landmark.datum(.right).point(on:sample)
        near((minus-V3(0.015,-0.100,0.030)).norm,0,"rotated reference minus X")
        near((plus-V3(0.015,0.140,0.030)).norm,0,"rotated reference plus X")
        near((try Landmark.massCentre.point(on:sample)-sample.frame.origin).norm,0,"mass centre landmark")
        near((try Landmark.vertex(1).point(on:sample)-sample.frame.point(sample.geometry.mesh.vertices[0])).norm,0,"mesh vertex landmark")
        for invalidIndex in [Int.min,0,sample.geometry.mesh.vertices.count+1] {
            rejects("invalid vertex reference") { try Landmark.vertex(invalidIndex).point(on:sample) }
        }
        store.measure(minus)
        check(store.measures.isEmpty,"measuring inactive")
        store.pointer = .measure
        store.measure(minus)
        store.measure(plus)
        near(try checked(store.distance),0.240,"dimension from reference points")
        store.measure(V3(.nan,0,0))
        check(store.measures.count==2,"measurement rejects nonfinite values")
        store.measure(.zero)
        check(store.measures==[.zero],"new measurement after both points")
        store.pointer = .select
        check(store.measures.isEmpty && !store.isDirty,"measurement is transient")
        let mass = try checked(store.body?.mass)
        check(!store.isDirty && store.history.past.isEmpty && store.error == nil, "clean first run")
        store.editPart("Length") { $0.size.length *= 0.5 }
        near(try checked(store.body?.mass), mass * 0.5, "edit propagates to mass")
        near(try checked(store.body?.bounds.span.x), 0.12, "edit propagates to geometry")
        let newer = store.project
        check(store.isDirty && store.history.canUndo, "dirty history")
        check(try ProjectFile.load(recovery) == newer, "recovery journal committed")
        let other = StudioStore(recovery: recovery)
        other.recoverIfNeeded()
        check(other.project == newer && other.isDirty && other.fileURL == nil, "recovery opens detached")
        check(!store.editPart("Broken") { $0.size.height = -.infinity }, "reject invalid edit")
        check(store.project == newer && store.history.past.count == 1 && store.error != nil, "invalid edit is atomic")
        store.error = nil
        for (i, data) in try corruptions(ProjectFile.data(newer)).enumerated() {
            try data.write(to: file)
            rejects("document corruption \(i)") { try store.open(file) }
            check(store.project == newer && store.history.past.count == 1 && store.isDirty, "retain document on bad open")
        }
        store.undo()
        check(store.project == original && !store.isDirty && !fm.fileExists(atPath: recovery.path), "undo cleans recovery")
        store.redo()
        check(store.project == newer && fm.fileExists(atPath: recovery.path), "redo makes recovery")
        try store.save(to: file)
        check(!store.isDirty && !fm.fileExists(atPath: recovery.path), "save removes journal")
        store.snap = true
        store.move(to: V3(0.0008, 0.0018, 0), key: "drag")
        store.move(to: V3(0.0025, 0.0018, 0), key: "drag")
        store.finish()
        check(store.selected?.pose.origin == V3(0.003,0.002,0), "snap to nearest")
        store.undo()
        check(store.project == newer, "coalesced drag")
        store.add(.sphere)
        check(store.selected?.kind == .sphere && store.scene.bodies.count == newer.parts.count + 1, "add primitive")
        let added = try checked(store.selection)
        store.toggleLock(added)
        let locked = store.project
        store.move(to: .zero)
        check(store.project == locked && store.error != nil, "locked move blocked")
        store.error = nil
        store.toggleVisibility(added)
        check(!store.scene.visible.contains { $0.part.id == added }, "hide locked component")
        store.toggleLock(added)
        store.duplicate()
        check(store.selection != added && store.selected?.hidden == false, "duplicate distinct")
        store.deleteSelected()
        check(store.project.parts.count == locked.parts.count, "delete one")
        try store.open(file)
        check(store.project == newer && !store.isDirty && !store.history.canUndo, "open resets history")
        check(!fm.fileExists(atPath: recovery.path), "replace drops owned recovery")
        store.annotate("Design revision B")
        store.finish()
        let revision = store.project
        try store.open(file) { false }
        check(store.project == revision && store.isDirty && store.history.canUndo, "cancel reopening the current file")
        check(try ProjectFile.load(file) == newer && ProjectFile.load(recovery) == revision, "cancel keeps disk and recovery distinct")
        try store.open(file) {
            try store.save(to:file)
            return true
        }
        check(store.project == revision && !store.isDirty && !store.history.canUndo, "reopen takes the post-save revision")
        check(try ProjectFile.load(file) == revision && store.fileURL == file, "memory and saved contents agree")
        check(!fm.fileExists(atPath:recovery.path), "saved revision clears the journal")

        store.annotate("Design revision C")
        store.finish()
        let nextRevision = store.project
        let target = dir.appendingPathComponent("alternative.spanvyr")
        try ProjectFile.save(original,to:target)
        try store.open(target) { try store.save(to:target); return true }
        check(store.project == nextRevision && store.fileURL == target && !store.isDirty, "Save As to the file being opened")
        check(try ProjectFile.load(file) == revision && ProjectFile.load(target) == nextRevision,"Save As preserves the previous file")
        store.annotate("Design revision D")
        store.finish()
        let pending = store.project
        let bad = Data("invalid snapshot".utf8)
        var calls = 0
        rejects("proposed file changed during confirmation") {
            try store.open(file) { calls += 1; try bad.write(to:file); return true }
        }
        check(calls == 1 && store.project == pending && store.isDirty && store.history.canUndo, "late validation failure retains draft")
        rejects("invalid proposal") { try store.open(file) { calls += 1; return true } }
        check(try calls == 1 && ProjectFile.load(recovery) == pending, "invalid file rejected before the save prompt")
        try store.open(target) { true }
        check(store.project == nextRevision && !store.isDirty && !store.history.canUndo, "discard only after validating replacement")
        check(!fm.fileExists(atPath:recovery.path),"successful discard cleans recovery")
        let invalid = Data("bad draft".utf8)
        try invalid.write(to: recovery)
        let restarted = StudioStore(recovery: recovery)
        restarted.recoverIfNeeded()
        check(restarted.error != nil && restarted.project == original, "invalid backup leaves launch usable")
        restarted.editPart("Try again") { $0.name = "Recovered" }
        let directory = recovery.deletingLastPathComponent()
        let preserved = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).first { $0.lastPathComponent.hasPrefix("Previous-") }
        check(try Data(contentsOf: checked(preserved)) == invalid, "bad draft preserved intact")
    }

    @MainActor private mutating func recoveryIsolationTests(under dir:URL) throws {
        let files = FileManager.default
        let drafts = dir.appendingPathComponent("Session",isDirectory:true)
        let link = dir.appendingPathComponent("Alias",isDirectory:true)
        try files.createDirectory(at:drafts,withIntermediateDirectories:true)
        try files.createSymbolicLink(at:link,withDestinationURL:drafts)
        for viaAlias in [false,true] {
            for save in [false,true] {
                let label = (save ? "Save As" : "Open") + (viaAlias ? " by alias" : " by path")
                let file = label + ".spanvyr"
                let journal = drafts.appendingPathComponent(file)
                let target = (viaAlias ? link : drafts).appendingPathComponent(file)
                let s = StudioStore(recovery:journal)
                s.annotate("Draft " + label)
                s.finish()
                let initial = s.project
                let before = try Data(contentsOf:journal)
                var asked = false
                rejects("reserved recovery \(label)") {
                    if save { try s.save(to:target) }
                    else { try s.open(target) { asked = true; return true } }
                }
                check(!asked && s.project == initial && s.fileURL == nil && s.isDirty && s.history.canUndo,
                      "reserved recovery \(label) leaves dirty session intact without asking to discard")
                check((try? Data(contentsOf:journal)) == before,"reserved recovery \(label) retains bytes")
            }
        }

        let fresh = drafts.appendingPathComponent("Fresh.spanvyr")
        let freshStore = StudioStore(recovery:fresh)
        rejects("reserved destination before the first edit") {
            try freshStore.save(to:link.appendingPathComponent(fresh.lastPathComponent))
        }
        check(!files.fileExists(atPath:fresh.path) && freshStore.fileURL == nil,"an unused journal name stays reserved")
        let caseSensitive = try drafts.resourceValues(forKeys:[.volumeSupportsCaseSensitiveNamesKey]).volumeSupportsCaseSensitiveNames
        check(ProjectFile.sameLocation(drafts.appendingPathComponent("FRESH.spanvyr"),fresh) == (caseSensitive != true),
              "journal aliases respect the volume’s case sensitivity")
        check(!ProjectFile.sameLocation(dir.appendingPathComponent(fresh.lastPathComponent),fresh),
              "same filename in a different folder is permitted")
        freshStore.annotate("Only the private draft")
        freshStore.finish()
        let twin = dir.appendingPathComponent("Other name.spanvyr")
        try files.linkItem(at:fresh,to:twin)
        check(ProjectFile.sameLocation(twin,fresh),"a hard link denotes the same file")
        rejects("hard-linked journal is not a permanent project") { try freshStore.save(to:twin) }
        check(freshStore.isDirty && freshStore.fileURL == nil,"hard link cannot remove the pending draft")
        let proposal = dir.appendingPathComponent("Candidate.spanvyr")
        try ProjectFile.save(Example.coupon.project(),to:proposal)
        var changed = false
        rejects("journal alias introduced during the open decision") {
            try freshStore.open(proposal) {
                changed = true
                try files.removeItem(at:proposal)
                try files.linkItem(at:fresh,to:proposal)
                return true
            }
        }
        check(changed && freshStore.isDirty && freshStore.fileURL == nil && freshStore.history.canUndo,
              "late alias refusal keeps history")
        check((try? ProjectFile.load(fresh)) == freshStore.project,"late alias refusal preserves recovery")
        let linkedJournal = drafts.appendingPathComponent("linked.spanvyr")
        let independent = dir.appendingPathComponent("original.spanvyr")
        let independentBytes = try ProjectFile.data(Example.bracket.project())
        try independentBytes.write(to:independent)
        try files.createSymbolicLink(at:linkedJournal,withDestinationURL:independent)
        let blocked = StudioStore(recovery:linkedJournal)
        blocked.recoverIfNeeded()
        check(blocked.error != nil && !blocked.isDirty && blocked.project == Example.rig.project(),"recovery refuses a substituted link")
        blocked.error = nil
        blocked.annotate("Keep this unsaved edit")
        blocked.finish()
        check(blocked.isDirty && blocked.error != nil && (try? Data(contentsOf:independent)) == independentBytes,
              "a linked recovery slot never writes through to the destination")
        check((try? files.destinationOfSymbolicLink(atPath:linkedJournal.path)) == independent.path,
              "a substituted link is never moved aside")
        let marker = Data("a replacement written outside this document".utf8)
        let saveJournal = drafts.appendingPathComponent("on-save.spanvyr")
        let s = StudioStore(recovery:saveJournal)
        s.annotate("Keep the new journal when saving")
        s.finish()
        try marker.write(to:saveJournal,options:.atomic)
        let destination = dir.appendingPathComponent("Permanent.spanvyr")
        try s.save(to:destination)
        check((try? ProjectFile.load(destination)) == s.project && !s.isDirty,"ordinary save still succeeds")
        check((try? Data(contentsOf:saveJournal)) == marker,"cleanup retains a replaced journal")

        let editJournal = drafts.appendingPathComponent("on-edit.spanvyr")
        let editing = StudioStore(recovery:editJournal)
        editing.annotate("First")
        editing.finish()
        try marker.write(to:editJournal,options:.atomic)
        editing.annotate("Second")
        editing.finish()
        let copies = try files.contentsOfDirectory(at:drafts,includingPropertiesForKeys:nil).filter {
            $0.lastPathComponent.hasPrefix("Previous-")
        }
        check(copies.count == 1 && (try? Data(contentsOf:copies[0])) == marker,"new backup preserves a changed journal")
        check((try? ProjectFile.load(editJournal)) == editing.project,"new revision remains recoverable")

        let directoryJournal = drafts.appendingPathComponent("unexpected.spanvyr")
        let interrupted = StudioStore(recovery:directoryJournal)
        interrupted.annotate("Original file")
        interrupted.finish()
        try files.removeItem(at:directoryJournal)
        try files.createDirectory(at:directoryJournal,withIntermediateDirectories:false)
        let child = directoryJournal.appendingPathComponent("unrelated.txt")
        try marker.write(to:child)
        interrupted.undo()
        check((try? Data(contentsOf:child)) == marker,"recovery cleanup must never remove a replacement directory")
        interrupted.redo()
        check((try? Data(contentsOf:child)) == marker && interrupted.isDirty && interrupted.error != nil,
              "backup reports the unexpected directory without moving it")
    }
}

private func corruptions(_ data: Data) throws -> [Data] {
    guard let root = try JSONSerialization.jsonObject(with: data) as? [String:Any],
          let parts = root["parts"] as? [[String:Any]], !parts.isEmpty,
          let size = parts[0]["size"] as? [String:Any] else { throw StudioError("Bad test fixture") }
    return try (0..<5).map { i in
        var doc = root, items = parts, dims = size
        switch i {
        case 0: items[0]["id"] = "missing"
        case 1: dims["height"] = "123"
        case 2: dims["height"] = 0
        case 3: doc["version"] = 200
        default: items[0]["name"] = "Name\u{0001}"
        }
        items[0]["size"] = dims
        doc["parts"] = items
        return try JSONSerialization.data(withJSONObject: doc)
    }
}
