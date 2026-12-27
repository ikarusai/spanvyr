import SwiftUI
import AppKit
import simd

extension V2 {
    var cg: CGPoint { CGPoint(x: x, y: y) }
}
extension CGSize {
    var vector: V2 { V2(width, height) }
}

/// AppKit owns local pointer events and keyboard focus. All edits go through StudioStore.
@MainActor final class SurfaceView: NSView {
    let store: StudioStore
    private var engine: MetalEngine?
    private var image: CGImage?
    private var errorText: String?
    private var lastSize = CGSize.zero
    private var lastRatio = 0.0
    private var model = Scene()
    private var activeID: UUID?
    private var camera = Camera()
    private var config = DisplaySettings()
    private var dark = false
    private var dragStart: V2?
    private var last = V2.zero
    private var dragged = false
    private var moveStart: V3?
    private var delayedPosition: V3?
    var focusID: UUID?
    private var panning = false
    private var quick = false
    private(set) var renderedFrames = 0
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var isOpaque: Bool { true }

    init(store: StudioStore) {
        self.store = store
        super.init(frame: .zero)
        do { engine = try MetalEngine() } catch { errorText = error.localizedDescription }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("3D viewport")
        setAccessibilityCustomActions([
            NSAccessibilityCustomAction(name:"Focus viewport") { [weak self] in
                guard let self else { return false }
                return window?.makeFirstResponder(self) == true
            },
            NSAccessibilityCustomAction(name:"Frame selected component") { [weak self] in
                guard let self, self.store.selected != nil else { return false }
                self.store.fit(onlySelection:true)
                return true
            },
            NSAccessibilityCustomAction(name:"Toggle projection") { [weak self] in
                guard let self else { return false }
                self.store.camera.perspective.toggle()
                return true
            },
            NSAccessibilityCustomAction(name:"Reset isometric view") { [weak self] in
                guard let self else { return false }
                self.store.preset(.home)
                return true
            }
        ])
        setAccessibilityHelp("Arrows orbit, Shift with arrows pans, plus and minus zoom. F frames all. Use the components list to select parts.")
    }
    required init?(coder: NSCoder) { nil }

    func configure(scene: Scene, id: UUID?, camera: Camera, config: DisplaySettings, dark: Bool) {
        if model.generation != scene.generation || activeID != id || self.camera != camera || self.config != config || self.dark != dark {
            self.model = scene
            activeID = id
            self.camera = camera
            self.config = config
            self.dark = dark
            invalidate()
        }
        let angle = camera.angles * (180 / Double.pi)
        var motion = ""
        if store.studying {
            if let reason = store.study.problem { motion = " No static result. " + reason }
            else { motion = " \(store.field.rawValue) in \(store.field.unit). Displayed displacement \(magnitude(store.gain)) times." }
            if store.selected?.kind == .truss { motion += " Joint \(store.jointIndex+1), member \(store.memberIndex+1)." }
        }
        let zoom = number(camera.zoom*100,places:1)
        let location = "Azimuth \(number(angle.x,places:1)), elevation \(number(angle.y,places:1)) degrees, zoom \(zoom) percent."
        setAccessibilityValue("\(scene.visible.count) visible components. Selected \(scene.body(id)?.part.name ?? "none"). \(camera.perspective ? "Perspective" : "Orthographic"). \(config.mode.rawValue). " + location + motion)
    }

    private func invalidate() {
        image = nil
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let ratio = quick ? 1 : min(window?.backingScaleFactor ?? 1, 2)
        if image == nil || lastSize != bounds.size || ratio != lastRatio {
            do {
                if let engine, bounds.width >= 1, bounds.height >= 1 {
                    image = try engine.image(scene: model, selection: activeID, camera: camera, config: config, dark: dark,
                                             size: bounds.size.vector, pixelRatio: ratio)
                    lastSize = bounds.size
                    lastRatio = ratio
                    renderedFrames += 1
                    errorText = nil
                }
            } catch { errorText = error.localizedDescription }
        }
        if let image, let context = NSGraphicsContext.current?.cgContext {
            context.draw(image, in: bounds)
        } else {
            NSColor.windowBackgroundColor.setFill()
            bounds.fill()
            ("Viewport unavailable\n" + (errorText ?? "Check Metal support.")).draw(in: bounds.insetBy(dx: 30,dy: 80),
                withAttributes: [.font:NSFont.systemFont(ofSize: 14),.foregroundColor:NSColor.labelColor])
        }
        if window?.firstResponder === self && NSApp.isFullKeyboardAccessEnabled {
            NSColor.keyboardFocusIndicatorColor.setStroke()
            let p = NSBezierPath(rect: bounds.insetBy(dx: 1, dy: 1))
            p.lineWidth = 2
            p.stroke()
        }
    }

    private func location(_ e: NSEvent) -> V2 {
        let p = convert(e.locationInWindow, from: nil)
        return V2(p.x,bounds.height - p.y)
    }
    private func start(_ e: NSEvent, pan: Bool) {
        window?.makeFirstResponder(self)
        let p = location(e)
        last = p
        dragStart = p
        dragged = false
        moveStart = nil
        delayedPosition = nil
        panning = pan || e.modifierFlags.contains(.shift) || store.pointer == .pan
        if !panning && store.pointer == .move {
            store.pick(at: p, size: bounds.size.vector)
            if let selected = store.selected, !selected.locked && store.explode == 0 { moveStart = store.scene.frames[selected.id]?.origin }
        }
    }

    private func drag(_ e: NSEvent) {
        guard let start = dragStart else { return }
        let p = location(e)
        guard dragged || (p-start).norm > 2 else { return }
        dragged = true
        quick = true
        if panning { store.camera.pan(p-last, size: bounds.size.vector) }
        else if store.pointer == .move, let origin = moveStart {
            let lens = camera.lens(bounds.size.vector)
            let depth = simd_dot(origin-camera.target,camera.back)
            let scale = camera.perspective ? max(0.01,1-depth/lens.distance) : 1
            let delta = (lens.focalPoint(p) - lens.focalPoint(start)) * scale
            if !store.scene.tools.isEmpty { delayedPosition = origin+delta }
            else { store.moveWorld(origin+delta,key:"drag") }
        } else if store.pointer != .move { store.camera.orbit(p-last) }
        last = p
    }
    private func end(_ e: NSEvent) {
        if !dragged && !panning && store.pointer != .move {
            store.pick(at: location(e), size: bounds.size.vector)
            if e.clickCount == 2 && store.pointer != .measure { store.fit(onlySelection: true) }
        }
        if let delayedPosition { store.moveWorld(delayedPosition) }
        delayedPosition = nil
        if quick { quick = false; invalidate() }
        dragStart = nil
        moveStart = nil
        store.finish()
    }
    override func mouseDown(with event: NSEvent) { start(event, pan: false) }
    override func mouseDragged(with event: NSEvent) { drag(event) }
    override func mouseUp(with event: NSEvent) { end(event) }
    override func otherMouseDown(with event: NSEvent) { start(event, pan: true) }
    override func otherMouseDragged(with event: NSEvent) { drag(event) }
    override func otherMouseUp(with event: NSEvent) { end(event) }
    override func rightMouseDown(with event: NSEvent) { start(event, pan: true) }
    override func rightMouseDragged(with event: NSEvent) { drag(event) }
    override func rightMouseUp(with event: NSEvent) { end(event) }
    override func scrollWheel(with event: NSEvent) {
        if event.modifierFlags.contains(.shift) {
            store.camera.pan(V2(event.scrollingDeltaX, -event.scrollingDeltaY), size: bounds.size.vector)
        } else {
            let factor = event.hasPreciseScrollingDeltas ? 0.008 : 0.10
            store.camera.magnify(exp((event.scrollingDeltaY * factor).clamped(-0.65,0.65)), at: location(event), size: bounds.size.vector)
        }
    }
    override func magnify(with event: NSEvent) {
        store.camera.magnify(1 + event.magnification, at: location(event), size: bounds.size.vector)
    }
    override func keyDown(with event: NSEvent) {
        let size = bounds.size.vector
        func arrows(_ delta: V2) {
            if event.modifierFlags.contains(.shift) { store.camera.pan(delta*20,size: size) }
            else { store.camera.orbit(delta*15) }
        }
        switch event.keyCode {
        case 123: arrows(V2(-1,0))
        case 124: arrows(V2(1,0))
        case 125: arrows(V2(0,1))
        case 126: arrows(V2(0,-1))
        case 51,117: if !store.studying { store.deleteSelected() }
        case 53: store.pointer = .select; store.select(nil)
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "f": store.fit(onlySelection: event.modifierFlags.contains(.shift))
            case "p": store.camera.perspective.toggle()
            case "+","=": store.camera.magnify(1.2, at: size/2, size: size)
            case "-": store.camera.magnify(1/1.2, at: size/2, size: size)
            case "1": store.preset(.front)
            case "3": store.preset(.right)
            case "7": store.preset(.top)
            case "0": store.preset(.home)
            case "[": store.adjacent(-1)
            case "]": store.adjacent(1)
            default: super.keyDown(with: event)
            }
        }
    }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; store.finish(); return true }
}

struct Surface: NSViewRepresentable {
    let store: StudioStore
    let scene: Scene
    let selection: UUID?
    let camera: Camera
    let config: DisplaySettings
    let dark: Bool
    let focusID: UUID

    func makeNSView(context: Context) -> SurfaceView { SurfaceView(store: store) }
    func updateNSView(_ view: SurfaceView, context: Context) {
        if let old = view.focusID, old != focusID { view.window?.makeFirstResponder(view) }
        view.focusID = focusID
        view.configure(scene: scene, id: selection, camera: camera, config: config, dark: dark)
    }
}
