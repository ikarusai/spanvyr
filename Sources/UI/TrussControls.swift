import SwiftUI

struct TrussControls: View {
    @Environment(StudioStore.self) private var store
    let part: Part
    let truss: Truss
    var joint: Int { store.jointIndex.clamped(0,truss.nodes.count-1) }
    var member: Int { store.memberIndex.clamped(0,truss.bars.count-1) }
    var node: TrussNode { truss.nodes[joint] }
    var bar: TrussBar { truss.bars[member] }
    @State private var from = 0
    @State private var to = 1

    var body: some View {
        @Bindable var store = store
        PanelGroup("Joints & loads") {
            ChoiceRow("Joint") {
                StudioChoice(label:"Joint",selection:joint,options:truss.nodes.indices.map { ($0,"Joint \($0+1)") }) { store.jointIndex = $0 }
            }
            Picker("Support",selection:Binding(get:{ node.support },set:{ s in update { $0.support = s } })) {
                ForEach(NodeSupport.allCases) { support in Text(support.rawValue).tag(support) }
            }
            NumberRow("Position X",node.point.x*1000) { v in update { $0.point.x = v/1000 } }
            NumberRow("Position Y",node.point.y*1000) { v in update { $0.point.y = v/1000 } }
            NumberRow("Force X",node.load.x,"N",by:5) { v in update { $0.load.x = v } }
            NumberRow("Force Y",node.load.y,"N",by:5) { v in update { $0.load.y = v } }
            Hint("Loads use local +X right and +Y up. Use a negative Y force to load downward.")
            HStack {
                Button("Add joint") {
                    let start = joint
                    let point = node.point + V2(0.03,0.03)
                    store.updateTruss("Add joint",id:part.id) { t in
                        t.nodes.append(TrussNode(point:point))
                    }
                    if let count = store.selected?.truss?.nodes.count, count > truss.nodes.count {
                        from = start
                        to = count-1
                        store.jointIndex = count-1
                        store.fit()
                    }
                }
                Button("Remove joint") {
                    let j = joint
                    store.updateTruss("Remove joint and bars",id:part.id) { t in try t.removeNode(j) }
                }.disabled(truss.nodes.count<=2)
            }
            Hint("A new joint needs connected bars. Removing a joint removes its incident bars.")
        }
        PanelGroup("Members") {
            Picker("Member",selection:$store.memberIndex) {
                ForEach(truss.bars.indices,id:\.self) { j in
                    let b = truss.bars[j]
                    Text("\(j+1) · \(b.a+1) → \(b.b+1)").tag(j)
                }
            }
            KeyValue("Length",millimetres(truss.length(bar)))
            if case .truss(let result) = store.study, result.members.indices.contains(member) {
                let r = result.members[member]
                KeyValue("Force",magnitude(r.force)+" N")
                KeyValue("Stress",magnitude(r.stress/1e6)+" MPa")
                KeyValue("Strain",magnitude(r.strain*1e6)+" µε")
            }
            Button("Remove bar \(member+1)") {
                let j = member
                store.updateTruss("Remove member",id:part.id) { $0.bars.remove(at:j) }
            }.disabled(truss.bars.count<=1)
            Rule()
            Text("Connect joints").fontUI(12.5,.semibold)
            HStack {
                Picker("From",selection:$from) {
                    ForEach(truss.nodes.indices,id:\.self) { Text("\($0+1)").tag($0) }
                }
                Picker("To",selection:$to) {
                    ForEach(truss.nodes.indices,id:\.self) { Text("\($0+1)").tag($0) }
                }
            }
            Button("Add bar") {
                store.updateTruss("Connect joints",id:part.id) { $0.bars.append(TrussBar(from,to)) }
                if let count = store.selected?.truss?.bars.count, count>truss.bars.count { store.memberIndex = count-1 }
            }.disabled(from==to)
            Hint("Every bar uses the same circular radius and material. Joints are ideal pins. Only explicit endpoints are connected.")
            Button("Reset to triangle") { store.updateTruss("Triangle truss",id:part.id) { $0 = .triangle } }
            Button("Reset to Warren bridge") { store.updateTruss("Warren bridge",id:part.id) { $0 = .warren } }
        }.onChange(of:truss.nodes.count) { _,n in from = min(from,n-1); to = min(to,n-1) }
    }
    func update(_ change: (inout TrussNode) -> Void) {
        let j = joint
        store.updateTruss("Edit joint \(j+1)",id:part.id) { state in
            if state.nodes.indices.contains(j) { change(&state.nodes[j]) }
        }
    }
}
