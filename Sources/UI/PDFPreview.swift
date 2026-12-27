import SwiftUI
import PDFKit

private struct PreviewID: Equatable {
    let scene: UUID
    let selection: UUID?
    let scope: OutputScope
    let kind: ExportKind
}

struct PDFPreview: View {
    @Environment(StudioStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    let kind:ExportKind
    @State private var preview:PDFDocument?
    @State private var error:String?
    @State private var page = 0
    @State private var zoom = 1.0
    @State private var textOnly = false
    @State private var last:PreviewID?

    var body: some View {
        let snapshot = store.output
        let key = PreviewID(scene:snapshot.scene.generation,selection:snapshot.selected,scope:snapshot.scope,kind:kind)
        VStack(spacing:0) {
            if let doc = preview, last == key {
                controls(doc)
                if let sheet = doc.page(at:page) {
                    if textOnly {
                        ScrollView {
                            Text(sheet.string ?? "No extractable text.")
                                .fontUI(15).textSelection(.enabled).lineSpacing(5)
                                .frame(maxWidth:.infinity,alignment:.leading).padding(20)
                        }
                    } else {
                        GeometryReader { geo in
                            let size = sheet.bounds(for:.mediaBox).size
                            let w = max(1,geo.size.width-30), h = max(1,geo.size.height-28)
                            let fit = min(w/max(1,size.width),h/max(1,size.height))
                            ScrollView([.horizontal,.vertical]) {
                                NativePDF(document:doc,page:page,kind:kind)
                                    .frame(width:fit*size.width*zoom,height:fit*size.height*zoom)
                                    .accessibilityLabel(kind.rawValue+", page "+String(page+1))
                                    .accessibilityValue(sheet.string ?? "")
                                    .padding(10)
                                    .frame(minWidth:geo.size.width,minHeight:geo.size.height)
                            }.id(page)
                        }
                    }
                }
            } else if let error, last == key {
                EmptyPanel(icon:"doc.text",title:"No preview",text:error)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ProgressView("Preparing "+kind.rawValue.lowercased()+"…")
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }.task(id:key) {
            do {
                try await Task.sleep(for:.milliseconds(120))
                let task = Task.detached(priority:.userInitiated) { try snapshot.generate(key.kind) }
                let data = try await withTaskCancellationHandler(operation:{ try await task.value },onCancel:{ task.cancel() })
                try Task.checkCancellation()
                guard let result = PDFDocument(data:data), result.pageCount>0 else { throw StudioError("Failed to read the preview.") }
                preview = result
                page = (last?.kind == kind ? page : 0).clamped(0,result.pageCount-1)
                zoom = 1
                error = nil
                last = key
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
                preview = nil
                last = key
            }
        }
    }

    private func controls(_ doc:PDFDocument) -> some View {
        let i = Ink(scheme)
        let pages = "Page \(page+1) of \(doc.pageCount)"
        let size = "\(Int(zoom*100))% of fit"
        return HStack(spacing:4) {
            Tool("Previous page","chevron.left") { page -= 1 }.disabled(page==0).accessibilityValue(pages)
            Text("\(page+1) / \(doc.pageCount)").fontUI(12.5,.medium,mono:true).accessibilityLabel(pages)
            Tool("Next page","chevron.right") { page += 1 }.disabled(page+1>=doc.pageCount).accessibilityValue(pages)
            Spacer()
            Text(kind == .drawing ? "A3" : "A4").fontUI(12.5,.semibold).foregroundStyle(i.muted)
            Rule(vertical:true).frame(height:17).padding(.horizontal,6)
            Tool("Read page text","text.alignleft",active:textOnly) { textOnly.toggle() }
            if !textOnly {
            Tool("Zoom out","minus") { zoom -= 0.25 }.disabled(zoom<=0.5).accessibilityValue(size)
            Button(zoom == 1 ? "Fit" : "\(Int(zoom*100))%") { zoom = 1 }
                .frame(width:60).accessibilityLabel("Fit page").accessibilityValue(size)
            Tool("Zoom in","plus") { zoom += 0.25 }.disabled(zoom>=4).accessibilityValue(size)
            }
        }.frame(height:44).padding(.horizontal,14)
    }
}

private struct NativePDF:NSViewRepresentable {
    let document:PDFDocument
    let page:Int
    let kind:ExportKind
    func makeNSView(context:Context) -> PaperSurface { PaperSurface() }
    func updateNSView(_ view:PaperSurface, context:Context) {
        guard view.document !== document || view.number != page else { return }
        view.document = document
        view.number = page
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.image)
        view.setAccessibilityLabel(kind.rawValue+", page "+String(page+1)+" of "+String(document.pageCount))
        view.setAccessibilityValue(document.page(at:page)?.string ?? "")
        view.setAccessibilityHelp("Use Read page text to select or copy the contents.")
        view.needsDisplay = true
    }
}

/// Render the exact exported PDF stream into the native view. No asynchronous tile dependency.
final class PaperSurface:NSView {
    var document:PDFDocument?
    var number = 0
    override var isOpaque:Bool { true }
    override func draw(_ dirtyRect:NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.setFillColor(CGColor(gray:1,alpha:1))
        c.fill(bounds)
        guard let sheet = document?.page(at:number),let page = sheet.pageRef else { return }
        c.saveGState()
        c.concatenate(page.getDrawingTransform(.mediaBox,rect:bounds,rotate:0,preserveAspectRatio:true))
        c.drawPDFPage(page)
        c.restoreGState()
    }
}
