import Foundation

extension Checks {
    @MainActor mutating func outputTests() async throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:temp,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:temp) }
        let store = try StudioStore(initial:Fixtures.review())
        store.workspace = .documentation
        store.annotate("Trial")
        store.annotate("Trial note")
        store.finish()
        check(store.history.past.count==1 && store.output.project.note == "Trial note","one annotation action")
        store.undo()
        check(store.project == (try Fixtures.review()),"undo annotation")
        var annotations = store.project
        for note in ["","@ 10 N\nGauge\t2\r\nReference","µm · α",String(repeating:"é",count:1000)] {
            annotations.note = note
            check(try ProjectFile.decode(ProjectFile.data(annotations)).note == note, "plain text annotation survives round trip")
        }
        for bad in [String(repeating:"é",count:1000)+"a","Note\u{0}hidden","\u{7f}","\u{81}"] {
            annotations.note = bad
            rejects("invalid annotation") { try annotations.validate() }
        }
        let first = store.output
        let baseline = try first.generate(.stl)
        store.workspace = .assembly
        store.setExplode(1.0)
        check(try store.output.generate(.stl)==baseline,"explosion has no effect on exports")
        store.workspace = .simulation
        store.animateFrame(0.4)
        check(try store.output.generate(.stl)==baseline,"animation has no effect on exports")
        let file = temp.appendingPathComponent("prior.obj")
        let sentinel = Data("Existing file".utf8)
        try sentinel.write(to:file)
        store.requestExport(.obj,to:file)
        check(store.busy != nil,"asynchronous task")
        store.cancelRebuild()
        try await Task.sleep(for:.milliseconds(90))
        check(try Data(contentsOf:file)==sentinel && store.busy==nil,"cancel keeps previous data")
        store.requestExport(.report,to:file)
        check(try Data(contentsOf:file)==sentinel && store.error != nil,"reject wrong extension")
        store.error = nil
        store.requestExport(.stl,to:URL(string:"https://example.invalid/only-a-test.stl")!)
        check(store.busy==nil && store.error != nil,"reject non-file destination")
        store.error = nil
        let permanent = temp.appendingPathComponent("project.spanvyr")
        try store.save(to:permanent)
        let linked = temp.appendingPathComponent("linked.csv")
        try fm.createSymbolicLink(at:linked,withDestinationURL:permanent)
        store.requestExport(.bill,to:linked)
        check(store.busy == nil && store.error != nil,"reject an export aimed at the active document through a link")
        store.error = nil
        let late = temp.appendingPathComponent("late.csv")
        store.requestExport(.bill,to:late)
        check(store.busy != nil,"valid destination starts the export")
        try fm.createSymbolicLink(at:late,withDestinationURL:permanent)
        for _ in 0..<100 where store.busy != nil { try await Task.sleep(for:.milliseconds(15)) }
        check(store.busy == nil && store.error != nil,"export repeats destination check before the write")
        check((try? fm.destinationOfSymbolicLink(atPath:late.path)) == permanent.path &&
              (try? ProjectFile.load(permanent)) == store.project,"late link and project remain intact")
        store.error = nil
        for output in ExportKind.allCases {
            if output == .step && !CommandLine.arguments.contains("--kernel") { continue }
            let target = temp.appendingPathComponent(output.rawValue+"."+output.type)
            store.requestExport(output,to:target)
            for _ in 0..<1200 {
                if store.busy==nil { break }
                try await Task.sleep(for:.milliseconds(50))
            }
            check(store.error==nil && store.busy==nil,"export \(output) · \(store.error ?? "no error")")
            if fm.fileExists(atPath:target.path) {
                check(try Data(contentsOf:target).count>90,"nonempty "+output.rawValue)
            } else { check(false,"missing file "+output.rawValue) }
            store.error = nil
        }
        store.outputScope = .component
        check(try store.output.generate(.stl).count < baseline.count,"scope selects a component")
        check(try store.output.generate(.bill) == first.generate(.bill),"BOM always uses production assembly")
        store.select(nil)
        check(store.output.issue(.drawing) != nil && store.output.issue(.simulation) != nil,"no implicit export selection")
        try store.replace(Example.blank.project())
        for kind in ExportKind.allCases where kind != .report { check(store.output.issue(kind) != nil,"empty "+kind.title) }
        check(try first.generate(.stl) == baseline,"frozen output still valid after document replacement")
    }
}
