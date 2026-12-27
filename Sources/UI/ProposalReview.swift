import SwiftUI

struct ProposalReview: View {
    @Environment(StudioStore.self) private var store
    @State private var text = ""
    @State private var pending:Proposal?
    @State private var change = ""
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            Hint("Paste the proposal object from the local MCP server. Only one dimension can change. The IDE checks the base revision and rebuilds on approval.")
            SourceEditor(text:$text,names:[],editable:true,scale:store.textScale,dark:false) { _ in
                pending = nil
                change = ""
            }.frame(height:160).accessibilityLabel("Proposal JSON")
            if !change.isEmpty { Text(change).fontUI(14,.medium,mono:true).textSelection(.enabled) }
            if pending != nil { Hint("Approval replaces any parameter expressions on this component with numeric values. Requirements stay fixed. Review the new results before export.",warning:true) }
            HStack {
                Button("Inspect change") {
                    do {
                        let item = try Proposal.decode(text)
                        let (part,old) = try item.preview(in:store.project)
                        change = part.name+" · "+String(part.id.uuidString.prefix(8))+"\n"+item.field+"  "+entryLabel(old)+" → "+entryLabel(item.value)+" mm"
                        pending = item
                    } catch { pending = nil; change = error.localizedDescription }
                }
                Spacer()
                Button("Reject") { store.sheet = nil }
                Button("Approve & rebuild") {
                    guard let pending else { return }
                    do {
                        let (target,_) = try pending.preview(in:store.project)
                        if store.editPart("Approved dimension change",id:target.id,{ $0 = target }) {
                            store.sheet = nil
                            store.select(target.id)
                            store.workspace = .verify
                        }
                    } catch { store.error = error.localizedDescription }
                }.buttonStyle(.borderedProminent).disabled(pending == nil)
            }
        }.padding(18)
    }
}
