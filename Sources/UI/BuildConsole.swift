import SwiftUI
import AppKit

extension StudioStore {
    func copyText(_ text:String,description:String,pasteboard:NSPasteboard = .general) {
        pasteboard.clearContents()
        if pasteboard.setString(text,forType:.string) { message = "Copied "+description }
        else { error = "Cannot copy "+description+" to the clipboard." }
    }
}

struct BuildConsole: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""
    var body: some View {
        let i = Ink(scheme), lines = consoleLines(store.log,query)
        VStack(spacing:0) {
            HStack(spacing:5) {
                Image(systemName:"magnifyingglass").fontUI(12).foregroundStyle(i.muted).accessibilityHidden(true)
                StudioInput(label:"Search console",value:query,placeholder:"Search console",numeric:false,live:{ query = $0 })
                if !query.isEmpty {
                    Tool("Clear console search","xmark.circle.fill") { query = "" }
                }
                Text("\(lines.count)").fontUI(11,mono:true).foregroundStyle(i.muted)
                Tool("Copy displayed entries","doc.on.doc") {
                    store.copyText(lines.joined(separator:"\n"),description:"console entries")
                }.disabled(lines.isEmpty)
                Tool("Clear console","trash") { store.log.removeAll(); query = "" }.disabled(store.log.isEmpty)
            }.padding(.horizontal,10).frame(height:32).background(i.field)
            ScrollView {
                Text(lines.isEmpty ? (query.isEmpty ? "No log entries" : "No matching entries") : lines.joined(separator:"\n"))
                    .fontUI(12,mono:true).textSelection(.enabled).lineSpacing(4)
                    .frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,12).padding(.vertical,6)
            }
        }.background(i.base).accessibilityElement(children:.contain).accessibilityLabel("Build console · newest first")
    }
}
