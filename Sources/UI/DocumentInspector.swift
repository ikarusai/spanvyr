import SwiftUI

struct DocumentInspector: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var editing = false
    @State private var endRequest = UUID()
    var body: some View {
        @Bindable var store = store
        let data = store.output
        let i = Ink(scheme)
        VStack(alignment:.leading,spacing:0) {
            PanelGroup("Project annotation") {
                AnnotationEditor(text:store.project.note,editing:$editing,change:store.annotate,finish:store.finish,endRequest:endRequest)
                    .padding(6)
                    .frame(height:104).background(i.field,in:RoundedRectangle(cornerRadius:6))
                    .overlay(RoundedRectangle(cornerRadius:6).stroke(editing ? i.accent : Color.clear).allowsHitTesting(false))
                    .onDisappear { store.finish() }
                HStack {
                    Hint("On drawing and report")
                    Spacer()
                    if editing { Button("Done") { endRequest = UUID() } }
                }
            }
            PanelGroup("Geometry export") {
                Picker("Scope",selection:$store.outputScope) {
                    ForEach(OutputScope.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("Geometry scope")
                if let message = data.issue(.drawing) {
                    Hint(message,warning:true)
                } else {
                    Hint(store.outputScope == .assembly ? "All production instances in world coordinates, including hidden items." : "One unplaced source in local coordinates. Patterns are omitted.")
                    KeyValue("Subject",data.subject)
                    HStack {
                        ForEach(ExportKind.mesh) { kind in
                            Button(kind.type.uppercased()+"…") { store.exportFile(kind) }
                                .accessibilityLabel("Export "+kind.title)
                                .disabled(data.issue(kind) != nil)
                                .help(data.issue(kind) ?? kind.title)
                        }
                    }
                    Hint("OBJ and STL coordinates are in mm. Intersecting shells stay separate. Mesh exports do not fuse parts.")
                    if let message = data.issue(.step) { Hint(message,warning:true) }
                    else { Hint("STEP uses local FreeCAD. Studio checks the re-imported count and volume.") }
                }
            }
            PanelGroup("Design requirements") {
                if let report = try? Verification(store.project,store.scene) {
                    KeyValue(report.status,String(report.revision.prefix(12)))
                    HStack {
                        Button("JSON…") { store.saveChecks(false) }
                        Button("Markdown…") { store.saveChecks(true) }
                        Button("Review") { store.runChecks() }
                    }
                    if report.status != "PASS" { Hint("This revision has no passing suite. Geometry exports remain available for iteration.",warning:true) }
                }
            }
            PanelGroup("PDF and tables") {
                ForEach([ExportKind.drawing,.report]+ExportKind.tables) { kind in
                    let reason = data.issue(kind)
                    Button { store.exportFile(kind) } label: {
                        Label(kind.title,systemImage:kind.type == "pdf" ? "doc.text" : "tablecells")
                            .fontUI(12.5,.medium).frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,3)
                    }.disabled(reason != nil).help(reason ?? "Choose destination")
                        .accessibilityHint(reason ?? "Choose a local destination")
                }
                Hint("The static study uses the selected component. The sweep uses the Search settings. Bills, variants and trials cover the project.")
            }
            if let body = store.body {
                PanelGroup("Selected source") {
                    KeyValue("Name",body.part.name)
                    KeyValue("Unit mass",massLabel(body.mass))
                    let span = body.geometry.mesh.bounds.span
                    KeyValue("Local X",millimetres(span.x,places:4))
                    KeyValue("Local Y",millimetres(span.y,places:4))
                    KeyValue("Local Z",millimetres(span.z,places:4))
                    KeyValue("Properties",body.geometry.properties.source)
                }
            }
        }
    }
}
