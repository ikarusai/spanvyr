#if STUDIO_CHECKS
import SwiftUI
import PDFKit

extension EntryCheck {
    static func pdfView(in root:NSView) -> PaperSurface? {
        if let pdf = root as? PaperSurface { return pdf }
        for child in root.subviews { if let pdf = pdfView(in:child) { return pdf } }
        return nil
    }

    static func waitForPDF(in window:NSWindow, contains text:String) async throws -> PaperSurface {
        for _ in 0..<160 {
            if let root = window.contentView, let view = pdfView(in:root), let document = view.document,
               document.page(at:0)?.string?.contains(text) == true { return view }
            try await pause(60)
        }
        throw StudioError("PDF preview did not show "+text)
    }

    static func verifyInk(_ view:PaperSurface) throws {
        let frame = view.bounds
        try require(frame.width>150 && frame.height>150,"PDF page size")
        guard let image = view.bitmapImageRepForCachingDisplay(in:frame) else { throw StudioError("PDF snapshot") }
        view.cacheDisplay(in:frame,to:image)
        var marked = 0, total = 0
        for y in stride(from:10,to:image.pixelsHigh-10,by:5) {
            for x in stride(from:10,to:image.pixelsWide-10,by:5) {
                if let c = image.colorAt(x:x,y:y)?.usingColorSpace(.sRGB),c.redComponent < 0.83 { marked += 1 }
                total += 1
            }
        }
        let fraction = Double(marked)/Double(max(1,total))
        try require(fraction>0.003 && fraction<0.65,"Unexpectedly blank or obscured PDF page")
        print("PASS · native PDF surface · \(number(fraction*100,places:2))% dark samples")
    }

    static func documentTests(_ store:StudioStore, _ window:NSWindow) async throws {
        let rig = Example.rig.project()
        try store.replace(rig)
        store.workspace = .documentation
        store.documentTab = .drawing
        let first = try await waitForPDF(in:window,contains:"Flexure rig")
        try require(first.document?.pageCount == 1,"Assembly drawing")
        try await capture(window,"Drawing")
        try verifyInk(first)
        store.outputScope = .component
        _ = try await waitForPDF(in:window,contains:"Test beam")
        store.select(rig.parts[1].id)
        _ = try await waitForPDF(in:window,contains:rig.parts[1].name)
        store.annotate("Drawing revision check")
        store.finish()
        _ = try await waitForPDF(in:window,contains:"Drawing revision check")
        store.undo()
        store.outputScope = .assembly
        store.documentTab = .bill
        try await capture(window,"Bill")
        store.select(rig.parts[0].id)
        store.documentTab = .tools
        try await capture(window,"Tools")
        let firstInput = try selectedBeam(store)
        store.saveVariant(firstInput)
        store.simulateReadings()
        store.documentTab = .report
        let view = try await waitForPDF(in:window,contains:"ENGINEERING REPORT")
        try require((view.document?.pageCount ?? 0)>=4 && view.document?.string?.contains("SIMULATED")==true,
                    "Report preview and trial provenance")
        try await capture(window,"Report")
        try verifyInk(view)
        for item in ExportKind.allCases {
            if item == .step && !SolidKernel.available { continue }
            let file = folder.appendingPathComponent("Native "+item.rawValue+"."+item.type)
            store.requestExport(item,to:file)
            for _ in 0..<1000 {
                if store.busy==nil { break }
                try await pause(50)
            }
            guard store.error == nil && store.busy == nil else {
                throw StudioError("Save "+item.title+" · "+(store.error ?? "timed out"))
            }
            let bytes = try Data(contentsOf:file)
            try require(bytes.count>90,"Empty native export")
            print("PASS · export \(item.title) \(bytes.count) bytes")
        }
        print("PASS · native PDF view, scope and selection refresh, annotation, inventory, extensions, export")
    }
    private static func selectedBeam(_ store:StudioStore) throws -> BeamInput {
        guard let b = store.beam?.input else { throw StudioError("Beam selection missing.") }
        return b
    }
}
#endif
