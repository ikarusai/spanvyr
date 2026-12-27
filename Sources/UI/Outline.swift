import SwiftUI

struct InsertMenu: View {
    @Environment(StudioStore.self) private var store
    var words = true
    var body: some View {
        Menu {
            ForEach(Shape.allCases) { kind in
                Button { store.add(kind) } label: { Label(kind.title, systemImage: kind.icon) }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "plus").fontUI(14,.semibold)
                if words {
                    Text("Add").fontUI(12.5,.semibold)
                    Image(systemName: "chevron.down").fontUI(9,.bold)
                }
            }.padding(.horizontal, words ? 10 : 6).frame(height: 30)
                .foregroundStyle(words ? Color.white : Color.primary)
                .background(words ? Color(hex: 0x2065E4) : .clear, in: RoundedRectangle(cornerRadius: 6))
        }
        .lowKeyMenu().help("Add component").accessibilityLabel("Add component")
    }
}

struct Outline: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.studioScale) private var scale
    var body: some View {
        @Bindable var store = store
        let i = Ink(scheme)
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                PanelTitle("Components")
                if scale < 1.15 { Text("\(store.project.parts.count)").fontUI(11,.medium,mono: true).foregroundStyle(i.muted) }
                Spacer(minLength:0)
                Menu {
                    Picker("Show",selection:$store.partFilter) {
                        ForEach(PartFilter.allCases) { item in Text(item.rawValue).tag(item) }
                    }.pickerStyle(.inline)
                    Divider()
                    Button("Expand all") { store.collapsed = [] }
                    Button("Collapse all") { store.collapsed = Set(store.project.groups) }.disabled(!store.search.isEmpty)
                } label: {
                    Image(systemName:store.partFilter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                        .fontUI(14).foregroundStyle(store.partFilter == .all ? i.muted : i.accent)
                }.lowKeyMenu().accessibilityLabel("Component filters").accessibilityValue(store.partFilter.rawValue)
                InsertMenu(words: false)
            }.padding(.horizontal, 13).frame(height: 42)
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(i.quiet).accessibilityHidden(true)
                StudioInput(label:"Filter components",value:store.search,placeholder:"Filter parts",numeric:false,live:{ store.search = $0 })
                if !store.search.isEmpty {
                    Button { store.search = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("Clear filter")
                }
            }.padding(.horizontal, 9).frame(height: 30)
                .background(i.field, in: RoundedRectangle(cornerRadius: 7))
                .padding(.horizontal, 11).padding(.bottom, 9)
            if store.partFilter != .all {
                Button { store.partFilter = .all } label: {
                    HStack(spacing:6) {
                        Text(store.partFilter.rawValue).fontUI(11.5,.medium).lineLimit(1)
                        Spacer(minLength:2)
                        Text(String(store.filteredParts.count)).fontUI(11,mono:true)
                        Image(systemName:"xmark.circle.fill")
                    }.padding(.horizontal,9).frame(height:27).foregroundStyle(i.accent)
                        .background(i.selected,in:RoundedRectangle(cornerRadius:6))
                }.buttonStyle(.plain).accessibilityLabel("Clear component filter").padding(.horizontal,11).padding(.bottom,8)
            }
            Rule()
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        let parts = store.filteredParts
                        ForEach(store.project.groups, id: \.self) { group in
                            let rows = parts.filter { $0.group == group }
                            if !rows.isEmpty {
                                let open = !store.collapsed.contains(group) || !store.search.isEmpty
                                Button {
                                    if open { store.collapsed.insert(group) } else { store.collapsed.remove(group) }
                                } label: {
                                    HStack(spacing: 7) {
                                        Image(systemName: open ? "chevron.down" : "chevron.right").fontUI(10,.bold).frame(width: 11)
                                        Image(systemName: "folder").fontUI(13,.medium)
                                        Text(group).fontUI(12.5,.semibold).lineLimit(1)
                                        Spacer(minLength: 0)
                                        Text("\(rows.count)").fontUI(11,.regular,mono: true)
                                    }.foregroundStyle(i.muted).padding(.horizontal, 10).frame(height: 32).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain).accessibilityLabel(group)
                                .accessibilityValue("\(rows.count) components, " + (open ? "expanded" : "collapsed"))
                                .disabled(!store.search.isEmpty)
                                if open {
                                    ForEach(rows) { part in
                                        ComponentRow(part: part).id(part.id)
                                        if part.id == store.selection { FeatureNodes(part:part) }
                                    }
                                }
                            }
                        }
                        if parts.isEmpty {
                            EmptyPanel(icon: "cube.transparent", title: store.project.parts.isEmpty ? "Empty scene" : "No matches",
                                       text: store.project.parts.isEmpty ? "Use Add to create a component." : "Try another name, material or filter.")
                        }
                    }.padding(.horizontal, 6).padding(.vertical, 6)
                }
                .onChange(of: store.selection) { _, id in
                    if let id { reader.scrollTo(id) }
                }
            }
            Rule()
            HStack(spacing: 8) {
                if scale < 1.15 { Image(systemName: "scalemass") }
                Text(scale < 1.15 ? "Total mass" : "Mass").fontUI(12).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                Text(massLabel(store.scene.mass)).fontUI(12,.semibold,mono: true).lineLimit(1).minimumScaleFactor(0.8)
            }.foregroundStyle(i.muted).padding(.horizontal, 13).frame(height: 38)
                .accessibilityElement(children: .combine).help("Sum of component masses, including hidden parts")
        }
        .background(i.panel)
        .accessibilityElement(children: .contain).accessibilityLabel("Component hierarchy")
    }
}

struct ComponentRow: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let part: Part
    var body: some View {
        let i = Ink(scheme), active = store.selection == part.id
        HStack(spacing: 0) {
            Button { store.select(part.id) } label: {
                componentLabel(active:active)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(part.name), \(part.kind.title)")
            .accessibilityValue((part.hidden ? "Hidden" : "Visible") + (part.locked ? ", locked" : ""))
            .accessibilityAddTraits(active ? .isSelected : [])
            .help(part.name + " · " + part.material.name)
            Button { store.toggleVisibility(part.id) } label: {
                Image(systemName: part.hidden ? "eye.slash" : "eye")
                    .fontUI(12).foregroundStyle(active ? i.accent : i.quiet)
                    .frame(width: 29,height: 29).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel((part.hidden ? "Show " : "Hide ") + part.name)
        }
        .background(active ? i.selected : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        .contextMenu { componentActions(active:active) }
    }

    private func componentLabel(active:Bool) -> some View {
        let i = Ink(scheme)
        let isTool = store.scene.tools.contains(part.id)
        return HStack(spacing: 7) {
            Rectangle().fill(i.edge).frame(width: 1, height: 25).padding(.leading, 15).padding(.trailing, 3)
            Image(systemName: part.kind.icon).fontUI(14,.medium).frame(width: 17)
                .foregroundStyle(active ? i.accent : i.muted)
            Text(part.name).fontUI(12.5,active ? .semibold : .regular).lineLimit(1)
                .foregroundStyle(active ? i.accent : i.label)
            Spacer(minLength: 2)
            if isTool { Image(systemName:"link").fontUI(10).foregroundStyle(i.orange).help("Boolean tool · excluded from totals") }
            if part.locked { Image(systemName: "lock.fill").fontUI(10).foregroundStyle(i.muted) }
            Circle().fill(Color(rgb: part.finish.rgb)).frame(width: 8,height: 8)
                .overlay(Circle().stroke(i.label.opacity(0.25),lineWidth: 0.65))
        }
        .opacity(part.hidden ? 0.55 : 1)
        .frame(height: 29).contentShape(Rectangle())
    }

    @ViewBuilder private func componentActions(active:Bool) -> some View {
        Button("Frame \(part.name)") { store.select(part.id); store.fit(onlySelection: true) }
        if !part.hidden && [.design,.code,.parameters].contains(store.workspace) {
            Button(store.isolation != nil && active ? "Exit isolation" : "Isolate") { store.select(part.id); store.toggleIsolation() }
        }
        Button("Edit parameter links") { store.select(part.id); store.workspace = .parameters }
        if part.canStudyBeam { Button("Compare load cases") { store.select(part.id); store.workspace = .cases } }
        Button(part.locked ? "Unlock" : "Lock") { store.toggleLock(part.id) }
        Button("Duplicate") { store.select(part.id); store.duplicate() }
        Button("Delete", role: .destructive) { store.select(part.id); store.deleteSelected() }.disabled(part.locked)
    }
}
