#if STUDIO_CHECKS
import AppKit

extension EntryCheck {
    /// Exercise the actual window without changing display mode, font, or accessibility system preferences.
    static func layoutTests(_ store:StudioStore,_ window:NSWindow) async throws {
        let regimes:[(String,StudioTheme,Double,CGSize)] = [
            ("Compact",.dark,1,CGSize(width:960,height:650)),
            ("Large",.dark,1.25,CGSize(width:960,height:650)),
            ("Light",.light,1,CGSize(width:1200,height:770)),
            ("Portrait",.light,1.15,CGSize(width:980,height:1120))
        ]
        for (name,theme,scale,size) in regimes {
            store.theme = theme
            store.textScale = scale
            store.reduceMotion = true
            window.setContentSize(size)
            for space in Workspace.allCases {
                try store.replace([Workspace.parameters,.cases,.contacts,.matrix,.code].contains(space) ? Example.gantry.project() : Example.rig.project())
                store.workspace = space
                switch space {
                case .assembly:
                    store.assemblyTab = .inspect
                    store.setExplode(0.52)
                    store.display.cut = CutPlane(axis:.z,fraction:0.5)
                case .simulation:
                    store.field = .stress
                    store.probe = 0.5
                case .experiment:
                    store.simulateReadings()
                case .optimize:
                    try await waitForSearch(store)
                case .documentation:
                    _ = try await waitForPDF(in:window,contains:"Flexure rig")
                case .matrix:
                    store.lab.run(store.project,store.scene)
                    try await waitForStudy(store)
                case .design,.code,.verify,.parameters,.cases,.contacts:break
                }
                try await capture(window,name+"-"+space.rawValue)
                try require(store.error == nil, "Unable to display \(name) \(space.rawValue)")
                if space.hasViewport {
                    guard let host = window.contentView.flatMap(surface) else { throw StudioError("Viewport is missing") }
                    try require(host.bounds.width>=380 && host.bounds.height>=185 && host.renderedFrames>0, "Usable rendered viewport area")
                } else if space == .optimize && name == "Large" {
                    store.exploration = .challenge
                    try await waitForSearch(store)
                    try await capture(window,"Large-Challenge")
                    store.exploration = .sensitivity
                    try await capture(window,"Large-Sensitivity")
                }
            }
            if name == "Large" {
                for (sheet,caption) in [(StudioSheet.settings,"Settings"),(.learn,"Lesson"),(.elements,"Elements")] {
                    store.sheet = sheet
                    try await pause(380)
                    guard let panel = window.attachedSheet else { throw StudioError("Missing sheet") }
                    try await capture(panel,"Large-"+caption)
                    if sheet == .learn {
                        try await activate("One eighth",in:panel)
                        try await capture(panel,"Large-Answered")
                        try await activate("Results & equations",in:panel)
                        try await capture(panel,"Large-Equations")
                    }
                    store.sheet = nil
                    try await pause(300)
                }
                try store.replace(Example.bracket.project())
                store.openSketch(store.selection)
                try await pause(370)
                guard let sketch = window.attachedSheet else { throw StudioError("Missing sketch") }
                try await capture(sketch,"Large-Sketch")
                store.sheet = nil
                try await pause(340)
            }
        }
        store.reduceMotion = false
        store.theme = .dark
        store.textScale = 1
        try store.replace(Example.rig.project())
        window.setContentSize(NSSize(width:1440,height:900))
        print("PASS · five modes and seven secondary workspaces in four Mac window regimes plus large-text challenge and sheets")
    }
}
#endif
