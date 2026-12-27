import SwiftUI
import UniformTypeIdentifiers

struct RevisionPanel: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var repo:GitFile?
    @State private var selected = ""
    @State private var diff:RevisionDiff?
    @State private var images:[CGImage] = []
    @State private var title = ""
    @State private var loading = false
    @State private var notes:[String] = []
    var body: some View {
        let i = Ink(scheme)
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Button("Read local Git") { history() }.disabled(store.fileURL == nil)
                Button("Compare file…") { choose() }
                Button("Previous edit") {
                    if let p = store.history.past.last { compare(p.title) { [project = p.value.project] in project } }
                }.disabled(!store.history.canUndo)
                Spacer()
                if loading { ProgressView().controlSize(.small) }
                Text(store.isDirty ? "Unsaved edits" : "Saved state").fontUI(12).foregroundStyle(i.muted)
            }.disabled(loading)
            if let repo {
                HStack {
                    Text("On disk · "+repo.status)
                    Picker("File history",selection:$selected) {
                        Text("Choose revision").tag("")
                        ForEach(repo.commits,id:\.self) { Text($0.prefix(12)).tag($0) }
                    }.frame(width:270)
                    Button("Compare") {
                        let hash = selected
                        compare(String(hash.prefix(12))) { try repo.project(at:hash) }
                    }.disabled(selected.isEmpty || loading)
                }
            } else { Hint("Read up to 24 commits for the saved project in a trusted local checkout. You can also compare any project file or undo snapshot.") }
            if let diff, images.count == 2 {
                HStack(spacing:12) {
                    ForEach(0..<2,id:\.self) { n in
                        VStack(alignment:.leading) {
                            Text(n == 0 ? title : "Current design").fontUI(13,.semibold).lineLimit(1)
                            Image(decorative:images[n],scale:2).resizable().aspectRatio(contentMode:.fit)
                        }
                    }
                }
                HStack {
                    Label("Added",systemImage:"plus.circle.fill").foregroundStyle(i.green)
                    Label("Removed",systemImage:"minus.circle.fill").foregroundStyle(i.red)
                    Label("Changed",systemImage:"circle.fill").foregroundStyle(i.accent)
                    Spacer()
                    Hint("All production instances · shared scale")
                }.fontUI(12,.medium)
                ScrollView {
                    VStack(alignment:.leading,spacing:9) {
                        if diff.rows.isEmpty { Hint("No component changes.") }
                        ForEach(notes,id:\.self) { Text($0).fontUI(13,.medium) }
                        ForEach(diff.rows) { row in
                            Rule()
                            Text(row.change+" · "+row.name).fontUI(14,.semibold)
                            ForEach(Array(row.details.enumerated()),id:\.offset) { _,s in Text(s).fontUI(12,mono:true) }
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
                }
            } else {
                EmptyPanel(icon:"arrow.triangle.branch",title:"Compare revisions",text:"Inspect placements, section dimensions, features and comparable beam results.").frame(maxHeight:.infinity)
            }
        }.padding(18).frame(height:610)
    }
    private func history() {
        guard let url = store.fileURL else { return }
        loading = true
        Task {
            defer { loading = false }
            do {
                let file = try await Task.detached { try GitFile(url) }.value
                repo = file
                selected = file.commits.first ?? ""
            } catch { store.error = error.localizedDescription }
        }
    }
    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.spanvyr, .legacyProject]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        compare(url.lastPathComponent) { try ProjectFile.load(url) }
    }
    private func compare(_ caption:String, load:@escaping @Sendable () throws -> Project) {
        let current = store.project, live = store.scene
        loading = true
        Task {
            defer { loading = false }
            do {
                let (past,change) = try await Task.detached {
                    let old = try load()
                    return (old,try RevisionDiff(old,current,live))
                }.value
                guard store.project == current else { throw StudioError("Model changed. Compare again.") }
                let engine = try MetalEngine()
                var camera = Camera()
                camera.fit(points:change.before.framingPoints+change.after.framingPoints)
                images = try [change.before,change.after].map {
                    try engine.image(scene:$0,selection:nil,camera:camera,config:DisplaySettings(),dark:scheme == .dark,size:V2(410,225),pixelRatio:2)
                }
                notes = []
                if past.requirements != current.requirements { notes.append("Requirements changed") }
                if past.settings != current.settings { notes.append("Sweep inputs changed") }
                if past.readings != current.readings { notes.append("Notebook changed") }
                if past.parameters != current.parameters { notes.append("Project parameters, links or configurations changed") }
                if past.views != current.views { notes.append("Saved views changed") }
                title = caption
                diff = change
            } catch { store.error = error.localizedDescription }
        }
    }
}
