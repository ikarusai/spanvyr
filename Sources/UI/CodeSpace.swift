import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct CodeSpace: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var projectScope:Bool?
    @State private var consoleExpanded:Bool?

    private func panel(_ part:Part) -> some View {
        let book = store.book
        let available = !book.variables.isEmpty
        let shared = available && (projectScope ?? book.links.contains { $0.part == part.id })
        return VStack(spacing:0) {
            if available {
                HStack(spacing:4) {
                    ForEach([false,true],id:\.self) { project in
                        let active = project == shared
                        Button { projectScope = project } label: {
                            Text(project ? "Project" : "Component").fontUI(12.5,.medium)
                                .frame(maxWidth:.infinity,minHeight:28).contentShape(Rectangle())
                        }.buttonStyle(QuietStyle(active:active))
                            .accessibilityLabel(project ? "Project code" : "Component code")
                            .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }.padding(.horizontal,10).padding(.vertical,5)
                Rule()
            }
            ParameterPanel(part:part,book:shared ? book : nil)
                .id(shared ? "book-"+store.project.id.uuidString : part.id.uuidString)
        }
    }
    var body: some View {
        if let part = store.selected {
            GeometryReader { g in
                let expanded = consoleExpanded ?? (g.size.width >= 680 || g.size.height >= 680)
                VStack(spacing:0) {
                    if g.size.width >= 680 {
                        HStack(spacing:0) {
                            panel(part).frame(width:min(420,g.size.width*0.45))
                            Rule(vertical:true)
                            Viewport()
                        }
                    } else {
                        Viewport()
                        Rule()
                        panel(part).frame(height:g.size.height*(expanded ? 0.50 : 0.57))
                    }
                    Rule()
                    HStack {
                        Button { consoleExpanded = !expanded } label: {
                            HStack(spacing:6) {
                                Image(systemName:expanded ? "chevron.down" : "chevron.right").fontUI(10,.medium)
                                Label("Console",systemImage:"terminal").fontUI(12,.semibold)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel(expanded ? "Hide code console" : "Show code console")
                        Spacer()
                        if let b = store.beam {
                            let label = (store.selected?.scenarios.isEmpty == false) ? " primary peak" : " peak"
                            Text(number(b.mass*1000)+" g  ·  "+millimetres(b.peakDisplacement,places:5)+label)
                                .fontUI(12,mono:true).lineLimit(1).minimumScaleFactor(0.77)
                        }
                    }.padding(.horizontal,12).frame(height:34)
                    if expanded { BuildConsole().frame(height:min(113,g.size.height*0.15)) }
                }.background(Ink(scheme).bar)
            }
        } else {
            EmptyPanel(icon:"cube",title:"Select a component",text:"Select a part in the tree or add one in Design.")
        }
    }
}

struct ParameterPanel: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let part: Part
    let book:ParameterBook?
    private var shared:Bool { book != nil }
    private var locked:Bool { !shared && part.locked }
    private var filename:String { shared ? "project.py" : "parameters.py" }
    private var current:String { Self.source(part,book) }
    private static func source(_ part:Part,_ book:ParameterBook?) -> String {
        if let book { return (try? SharedCode.source(book)) ?? "" }
        return ParameterCode.source(part)
    }
    @State private var draft: String
    @State private var diagnostic: String?
    init(part: Part,book:ParameterBook?) {
        self.part = part
        self.book = book
        _draft = State(initialValue:Self.source(part,book))
    }
    var body: some View {
        let i = Ink(scheme)
        VStack(alignment:.leading,spacing:0) {
            HStack {
                Label(filename,systemImage:"chevron.left.forwardslash.chevron.right").fontUI(12.5,.medium)
                Spacer()
                Menu {
                    Button("Import assignments…") { loadAssignments() }.disabled(locked)
                    Button("Save assignments…") { saveAssignments() }.disabled(diagnostic != nil || draft != current)
                } label: { Image(systemName:"ellipsis.circle") }.lowKeyMenu().accessibilityLabel("Parameter file")
                if locked { Image(systemName:"lock.fill") }
                else if diagnostic != nil {
                    Button("Revert") { draft = current; diagnostic = nil }
                } else { Text("Live").fontUI(12,.medium).foregroundStyle(i.green) }
            }.padding(.horizontal,13).frame(height:40)
            Rule()
            SourceEditor(text:$draft,names:book?.variables.map(\.name) ?? ParameterCode.fields(part).map(\.0),
                         editable:!locked,scale:store.textScale,dark:i.dark,shared:shared) { text in
                apply(text,live:true)
            }
            Rule()
            if let diagnostic {
                Hint(diagnostic+" Last valid model retained.",warning:true).padding(12)
            } else if let book {
                Hint("\(book.variables.count) parameters · \(book.links.count) links. Use p_ names from earlier lines. Tab completes a name. Change links and names in Parameters.").padding(12)
            } else if let links = store.project.parameters?.links.filter({ $0.part == part.id }), !links.isEmpty {
                Hint("Linked in Parameters · "+links.map { $0.field.title+" = "+$0.expression }.joined(separator:" · ")+". Edit shared inputs in Project code.").padding(12)
            } else {
                Hint("Python assignments · Tab completes a field. Use earlier fields with + − × ÷ (type + - * /). Dimensions in mm, density in kg/m³, modulus in GPa, force in N. Visual edits regenerate literals. Other features stay in the project.").padding(12)
            }
        }
        .onChange(of:current) { _,updated in
            if updated != draft { draft = updated }
            diagnostic = nil
        }
        .onChange(of:store.busy) { _,busy in
            if busy == nil && draft != current && diagnostic == nil {
                diagnostic = store.error ?? "Rebuild did not finish."
            }
        }
        .task(id:draft) {
            do { try await Task.sleep(for:.milliseconds(700)); store.finish() } catch {}
        }
        .onDisappear { store.finish() }
    }

    private func apply(_ text:String,live:Bool) {
        guard store.busy == nil, !locked else { return }
        do {
            let accepted:Bool
            if shared {
                let book = try SharedCode.applying(text,to:store.book)
                let updated = try store.project.applying(book)
                accepted = store.transact("Python · Project",key:live ? "project-source" : nil) { $0.project = updated }
            } else {
                guard let original = store.selected, original.id == part.id else { return }
                let next = try store.applyingCode(text,to:original)
                accepted = store.editPart("Python · "+original.name,key:live ? "parameters-"+original.id.uuidString : nil,id:original.id) { $0 = next }
            }
            guard accepted else { diagnostic = store.error ?? "Change could not be applied."; return }
            diagnostic = nil
            if !live { draft = text }
            if store.busy == nil, let beam = store.beam {
                store.record("Euler–Bernoulli · "+number(beam.mass*1000)+" g · "+millimetres(beam.peakDisplacement,places:5)+" primary peak")
            }
        } catch {
            if live {
                diagnostic = error.localizedDescription
                store.record(error.localizedDescription)
            } else { store.error = error.localizedDescription }
        }
    }

    private func loadAssignments() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension:"py") ?? .plainText]
        panel.message = "Read numeric assignments into "+(shared ? "this project" : part.name)+". No arbitrary Python runs. Undo restores the previous parameters."
        guard panel.runModal() == .OK, let file = panel.url else { return }
        do {
            guard let code = String(data:try ProjectFile.readBytes(file),encoding:.utf8) else { throw StudioError("Use UTF-8 Python source.") }
            store.finish()
            apply(code,live:false)
        } catch { store.error = error.localizedDescription }
    }

    private func saveAssignments() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension:"py") ?? .plainText]
        panel.nameFieldStringValue = filename
        guard panel.runModal() == .OK, let file = panel.url else { return }
        do {
            try require(!ProjectFile.sameLocation(file,store.fileURL) && !ProjectFile.sameLocation(file,ProjectFile.recoveryURL),"Choose a separate parameter file.")
            try Data(current.utf8).write(to:file,options:.atomic)
            store.message = "Saved "+file.lastPathComponent
        } catch { store.error = error.localizedDescription }
    }
}

final class ParameterTextView: NSTextView {
    var names: [String] = []
    var shared = false
    override func insertTab(_ sender:Any?) {
        let cursor = selectedRange().location
        guard cursor != NSNotFound, cursor <= (string as NSString).length else { return }
        let left = (string as NSString).substring(to:cursor)
        let prefix = String(left.reversed().prefix { $0.isLetter || $0.isNumber || $0 == "_" }.reversed())
        let start = shared && prefix.hasPrefix(SharedCode.prefix) ? String(prefix.dropFirst(SharedCode.prefix.count)) : prefix
        if let field = names.first(where:{ $0.hasPrefix(start) && $0 != start }) {
            let scope = shared ? SharedCode.prefix : (left.dropLast(prefix.count).hasSuffix("part.") ? "" : "part.")
            insertText(scope+field,replacementRange:NSRange(location:cursor-prefix.utf16.count,length:prefix.utf16.count))
        } else { window?.selectNextKeyView(self) }
    }
}

struct SourceEditor: NSViewRepresentable {
    @Binding var text:String
    let names:[String]
    let editable:Bool
    let scale:Double
    let dark:Bool
    var shared = false
    let changed:(String)->Void
    final class Coordinator:NSObject,NSTextViewDelegate {
        var config:SourceEditor
        init(_ config:SourceEditor) { self.config = config }
        func textDidChange(_ notification:Notification) {
            guard let view = notification.object as? ParameterTextView else { return }
            config.text = view.string
            config.decorate(view)
            config.changed(view.string)
        }
        func textView(_ textView:NSTextView,shouldChangeTextIn range:NSRange,replacementString text:String?) -> Bool {
            guard let text else { return true }
            let limit = config.shared ? SharedCode.byteLimit : 8192
            return (textView.string as NSString).replacingCharacters(in:range,with:text).utf8.count <= limit
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context:Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let view = ParameterTextView(frame:scroll.bounds)
        view.isVerticallyResizable = true
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.isRichText = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.drawsBackground = false
        view.textContainerInset = NSSize(width:10,height:14)
        view.delegate = context.coordinator
        view.setAccessibilityLabel("Python parameter source")
        scroll.documentView = view
        return scroll
    }
    func updateNSView(_ scroll:NSScrollView,context:Context) {
        guard let view = scroll.documentView as? ParameterTextView else { return }
        context.coordinator.config = self
        view.names = names
        view.shared = shared
        view.setAccessibilityLabel(shared ? "Python project source" : (names.isEmpty ? "Proposal JSON" : "Python parameter source"))
        view.isEditable = editable
        if view.string != text { view.string = text }
        decorate(view)
    }
    func decorate(_ view: NSTextView) {
        guard let storage = view.textStorage else { return }
        let all = NSRange(location:0,length:storage.length)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 6
        let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.monospacedSystemFont(ofSize:13*scale,weight:.regular),.foregroundColor:NSColor.labelColor,.paragraphStyle:style]
        view.typingAttributes = attrs
        storage.beginEditing()
        storage.setAttributes(attrs,range:all)
        let identifier = shared ? #"\bp_[A-Za-z_][A-Za-z_0-9]*"# : #"\bpart\.[a-z_0-9]+"#
        let patterns:[(String,NSColor)] = [(identifier,dark ? .systemTeal : .systemBlue),(#"\b[0-9]+(?:\.[0-9]*)?(?:[eE][+-]?[0-9]+)?"#,.systemPurple),("#.*",.secondaryLabelColor)]
        for (pattern,color) in patterns {
            if let regex = try? NSRegularExpression(pattern:pattern) {
                for match in regex.matches(in:view.string,range:all) { storage.addAttribute(.foregroundColor,value:color,range:match.range) }
            }
        }
        storage.endEditing()
    }
}
