import Foundation
import AppKit
import simd

extension Checks {
    @MainActor mutating func renderTests() throws {
        let scene = try Scene.evaluate(Example.rig.project())
        let marker = V3(0.04,0.07,0.1)
        var cam = Camera()
        cam.angles = .zero
        var lens = Lens(camera: cam, size: V2(800,600), scale: 2000, distance: 0.5)
        near((lens.project(marker) - V2(480,160)).norm, 0, "ortho projection", absTol: 1e-10)
        lens.camera.perspective = true
        near((lens.project(marker) - V2(500,125)).norm, 0, "perspective projection", absTol: 1e-10)
        check(lens.loadDirection(.zero,at:marker) == .absent,"no arrow at zero load")
        for view in [ViewAngle.front,.back,.top,.bottom] {
            var side = Camera(angles:view.angles)
            side.fit(points:scene.framingPoints)
            let l = side.lens(V2(800,600))
            let down = l.loadDirection(-Axis.y.unit,at:marker)
            let up = l.loadDirection(Axis.y.unit,at:marker)
            if view == .front || view == .back {
                check(up == .arrow(V2(0,-1)) && down == .arrow(V2(0,1)), "projected vertical load \(view)")
                let x = l.projectedDirection(Axis.x.unit,at:marker)
                let y = l.projectedDirection(-Axis.y.unit,at:marker)
                near(x.cross(y),view == .front ? 1 : -1, "moment reverses with viewpoint")
            } else {
                check(down == (view == .top ? .intoScreen : .outOfScreen),"downward end-on force \(view)")
                check(up == (view == .top ? .outOfScreen : .intoScreen),"upward end-on force \(view)")
            }
        }
        for perspective in [false,true] {
            for size in [V2(300,680), V2(690,414), V2(1600,850)] {
                for view in ViewAngle.allCases {
                    cam.angles = view.angles
                    cam.perspective = perspective
                    cam.fit(points: scene.framingPoints)
                    let l = cam.lens(size)
                    let point = l.project(marker)
                    let ray = l.ray(at: point)
                    near(ray.direction.norm, 1, "unit ray")
                    near(simd_cross(ray.direction, marker - ray.eye).norm, 0, "reverse projection", absTol: 1e-9)
                    check(simd_dot(ray.direction,marker - ray.eye) > 0, "positive hit")
                    let vector = V3(0.001,-0.0005,0.0002)
                    let actual = l.projectedDirection(vector,at:marker)
                    let between = l.project(marker+vector)-point
                    near(actual.cross(between),0,"perspective load line stays on its projected axis",absTol:1e-11)
                    check(simd_dot(actual,between) > 0, "perspective arrow sign")
                    let fitted = scene.framingPoints.map(l.project)
                    check(fitted.allSatisfy { $0.x > 0 && $0.x < size.x && $0.y > 0 && $0.y < size.y }, "fit \(view) \(size)")
                    let anchor = l.focalPoint(point)
                    cam.magnify(1.25, at: point, size: size)
                    near((cam.lens(size).project(anchor) - point).norm,0,"zoom anchor", absTol: 1e-9)
                    cam.pan(V2(12,-25),size:size)
                    near((cam.lens(size).project(anchor) - point - V2(12,-25)).norm,0,"pan",absTol: 1e-9)
                }
            }
        }
        let tetra = Mesh(vertices: [.zero,Axis.x.unit,Axis.y.unit,Axis.z.unit],
                         faces: [Tri(0,2,1),Tri(0,3,2),Tri(0,1,3),Tri(1,2,3)])
        near(tetra.quality.volume, 1/6, "tetra volume")
        check(tetra.quality.closed, "closed tetrahedron")
        var reversed = tetra
        reversed.faces[3] = Tri(3,2,1)
        check(reversed.quality.inconsistent == 3 && !reversed.quality.closed, "orientation diagnostics")
        if CommandLine.arguments.contains("--cpu") { return }
        let engine = try MetalEngine()
        cam = Camera()
        cam.fit(points: scene.framingPoints)
        var config = DisplaySettings()
        var images = Set<Data>()
        for mode in RenderMode.allCases {
            config.mode = mode
            let image = try engine.image(scene: scene, selection: scene.bodies[0].part.id, camera: cam, config: config, dark: mode != .solid,
                                         size: V2(1000,700))
            check(image.width == 1000 && image.height == 700, "render dimensions")
            let bytes = try checked(NSBitmapImageRep(cgImage:image).representation(using: .png, properties: [:]))
            check(bytes.count > 10000 && images.insert(bytes).inserted, "distinct nonblank \(mode)")
            try bytes.write(to: URL(fileURLWithPath: "Build/\(mode.rawValue).png"))
        }
        let start = CFAbsoluteTimeGetCurrent()
        for _ in 0..<20 {
            cam.orbit(V2(3,1))
            _ = try engine.image(scene: scene, selection: scene.bodies[0].part.id, camera: cam, config: config, dark: true,
                                 size: V2(1000,700))
        }
        print("Metal · \(engine.device.name) · 20 warm \(config.mode.rawValue.lowercased()) frames · \(fixed((CFAbsoluteTimeGetCurrent() - start)*50, 2)) ms/frame at 1000×700")
    }
}
