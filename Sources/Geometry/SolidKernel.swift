import Foundation
import simd
#if os(macOS)
import Darwin
#endif

struct KernelFrame: Encodable, Equatable, Sendable {
    let columns: [V3]
    let origin: V3
    init(_ f: Frame) {
        columns = [f.basis[0], f.basis[1], f.basis[2]]
        origin = f.origin
    }
}

struct KernelInstance: Encodable, Equatable, Sendable {
    let id: UUID
    let frame: KernelFrame
}

struct KernelOperation: Encodable, Equatable, Sendable {
    var kind: FeatureKind
    var amount: Double
    var axis: Axis
    var allEdges: Bool
    var offset: V2
    var operand: UUID?
    var relative: KernelFrame?
}

struct KernelSource: Encodable, Equatable, Sendable {
    var id: UUID
    var kind: Shape
    var size: Dimensions
    var form: Form
    var outline: [V2]
    var profileCenter: V2
    var ops: [KernelOperation]
    var output: Bool
}

struct SolidPlan: Encodable, Equatable, Sendable {
    let version = 1
    var sources = [KernelSource]()
    var instances = [KernelInstance]()
    var inspectionPairs: [[Int]]?

    /// Prune unrelated branches. Rigid moves only invalidate a Boolean when the relative frame changes.
    static func make(_ project: Project, frames: [UUID:Frame], instances: [KernelInstance] = []) throws -> Self {
        var plan = Self(instances: instances)
        let export = !instances.isEmpty
        let targets = export ? Set(instances.map(\.id)) : Set(project.parts.filter(\.requiresKernel).map(\.id))
        guard !targets.isEmpty else { return plan }
        let byID = Dictionary(uniqueKeysWithValues:project.parts.map { ($0.id,$0) })
        var needed = targets
        for p in project.parts { needed.formUnion(p.toolIDs) }
        let order = try project.componentOrder()
        for id in order where needed.contains(id) {
            guard let p = byID[id], let world = frames[id] else { throw StudioError("Unresolved component placement.") }
            let outline = try p.sketch?.outline() ?? []
            let ops = try p.activeFeatures.map { op -> KernelOperation in
                var relative: KernelFrame?
                if let target = op.operand {
                    guard let tool = frames[target] else { throw StudioError("Missing Boolean tool.") }
                    relative = KernelFrame(world.inverse.applying(tool))
                }
                return KernelOperation(kind:op.kind,amount:op.amount,axis:op.axis,allEdges:op.allEdges,
                                       offset:op.offset,operand:op.operand,relative:relative)
            }
            plan.sources.append(KernelSource(id:id,kind:p.kind,size:p.size,form:p.form ?? Form(),outline:outline,
                                             profileCenter:polygonCentroid(outline) ?? .zero,ops:ops,output:!export && targets.contains(id)))
        }
        return plan
    }
}

struct SolidCache: Sendable {
    var plan: SolidPlan
    var shapes: [UUID:Geometry]
}

struct KernelContact: Decodable, Sendable {
    var distance_m:Double?
    var intersection_m3:Double?
    var error:String?
}

private struct KernelReply: Decodable {
    struct Solid: Decodable {
        let volume: Double
        let surface: Double
        let centroid: V3
        let vertices: [V3]
        let faces: [Tri]

        func validated() throws -> Geometry {
            try require(volume.isFinite && volume > 0 && surface.isFinite && surface > 0 && centroid.finite, "Invalid kernel mass properties.")
            let mesh = Mesh(vertices:vertices,faces:faces)
            try mesh.validate()
            let q = mesh.quality
            try require(q.closed, "The kernel display mesh isn’t closed. Adjust feature dimensions or simplify the profile.")
            try require(abs(q.volume / volume - 1) < 0.035 && abs(q.surface / surface - 1) < 0.035,
                        "The mesh deviates from the solid by more than 3.5%. Simplify thin or curved features.")
            return Geometry(mesh:mesh, properties:Properties(volume:volume,surface:surface,centroid:centroid,source:"OCCT solid"))
        }
    }
    var results: [String:Solid]?
    var error: String?
    var occt: String?
    var freecad: String?
    var stepCount: Int?
    var stepVolume: Double?
    var contacts:[KernelContact]?
}

enum SolidKernel {
    static let interpreter = URL(fileURLWithPath:"/Applications/FreeCAD.app/Contents/Resources/bin/python")
    static var script: URL? {
        #if STUDIO_TESTS
        return URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("Bridge/Kernel.py")
        #elseif SPANVYR_CLI
        return Bundle.main.executableURL?.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Bridge/Kernel.py")
        #else
        return Bundle.main.url(forResource:"Kernel",withExtension:"py")
        #endif
    }
    static var available: Bool {
        #if os(macOS)
        if let script, ProcessInfo.processInfo.environment["SPANVYR_DISABLE_KERNEL"] != "1",
           (try? script.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])).map({ $0.isRegularFile == true && $0.isSymbolicLink != true }) == true {
            return FileManager.default.isExecutableFile(atPath:interpreter.path) && FileManager.default.isReadableFile(atPath:script.path)
        }
        #endif
        return false
    }
    static let missing = "This operation needs a local FreeCAD installation at /Applications/FreeCAD.app. Native primitives and straight sketch extrusions work independently."

    static func resolve(_ plan: SolidPlan, previous: SolidCache?) throws -> SolidCache? {
        if plan.sources.isEmpty { return nil }
        if let previous, previous.plan == plan { return previous }
        let (reply,_) = try invoke(plan)
        var geometries = [UUID:Geometry]()
        for source in plan.sources where source.output {
            guard let solid = reply.results?[source.id.uuidString] else { throw StudioError("Missing regenerated solid.") }
            geometries[source.id] = try solid.validated()
        }
        return SolidCache(plan:plan,shapes:geometries)
    }

    static func step(_ project: Project, scene: Scene, scope:OutputScope = .assembly, selected:UUID? = nil) throws -> Data {
        let solids = try scene.output(scope,selected:selected)
        try require(!solids.isEmpty, "There are no solid components to export.")
        try require(!solids.contains { $0.part.kind == .truss }, "STEP export supports solid components only. Use OBJ or STL for a truss.")
        let instances = solids.map { KernelInstance(id:$0.part.id,frame:KernelFrame($0.frame)) }
        let plan = try SolidPlan.make(project, frames:scene.frames,instances:instances)
        let (reply,data) = try invoke(plan)
        let volume = solids.reduce(0.0) { $0 + $1.geometry.properties.volume }
        guard let data, reply.stepCount == solids.count, let restored = reply.stepVolume,
              abs(restored-volume) <= max(1e-15,volume*2e-6) else {
            throw StudioError("STEP did not preserve the solid count and model volume.")
        }
        return data
    }

    /// The bridge measures each requested instance pair in the same world frame
    /// used for STEP. A failed pair has no synthetic distance or volume.
    static func contacts(_ project:Project,scene:Scene,pairs:[[Int]]) throws -> (String,[KernelContact]) {
        let production = scene.production
        try require(!pairs.isEmpty && pairs.count <= 512,"Choose 1–512 solid pairs.")
        let ids = Set(pairs.flatMap { $0 }).sorted()
        try require(ids.allSatisfy { production.indices.contains($0) && production[$0].part.kind != .truss },
                    "Use solid instances for kernel measurements.")
        let instances = ids.map { KernelInstance(id:production[$0].part.id,frame:KernelFrame(production[$0].frame)) }
        var plan = try SolidPlan.make(project,frames:scene.frames,instances:instances)
        let local = Dictionary(uniqueKeysWithValues:ids.enumerated().map { ($0.element,$0.offset) })
        plan.inspectionPairs = pairs.map { pair in pair.compactMap { local[$0] } }
        let (reply,_) = try invoke(plan)
        guard let rows = reply.contacts, rows.count == pairs.count, let version = reply.occt else {
            throw StudioError("Incomplete solid inspection.")
        }
        return ("OCCT "+version,rows)
    }

    private static func invoke(_ plan: SolidPlan) throws -> (KernelReply, Data?) {
        #if os(macOS)
        guard available, let script else { throw StudioError(missing) }
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("StudioSolid-" + UUID().uuidString, isDirectory:true)
        try fm.createDirectory(at:root,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer { try? fm.removeItem(at:root) }
        let request = try JSONEncoder().encode(plan)
        try require(request.count <= 8*1024*1024, "The solid request is too large.")
        try request.write(to:root.appendingPathComponent("input.json"), options:.atomic)
        let process = Process()
        process.currentDirectoryURL = root
        process.executableURL = interpreter
        process.arguments = ["-I","-B",script.path]
        process.environment = ["HOME":root.path, "PATH":"/usr/bin:/bin","TMPDIR":root.path,"FREECAD_USER_HOME":root.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let ended = DispatchSemaphore(value:0)
        process.terminationHandler = { _ in ended.signal() }
        try process.run()
        let limit = DispatchTime.now() + (plan.instances.isEmpty ? 22 : 45)
        while ended.wait(timeout:.now() + .milliseconds(100)) == .timedOut {
            if Task.isCancelled || DispatchTime.now() > limit {
                if process.isRunning { process.terminate() }
                if ended.wait(timeout:.now() + 1) == .timedOut, process.isRunning {
                    _ = Darwin.kill(process.processIdentifier, SIGKILL)
                    process.waitUntilExit()
                }
                throw StudioError(Task.isCancelled ? "Solid operation cancelled." : "Solid operation timed out. Simplify the feature or try fewer edges.")
            }
        }
        try require(process.terminationStatus == 0, "The local solid kernel exited without a valid result. Check FreeCAD compatibility and feature dimensions.")
        func read(_ name: String, cap: Int) throws -> Data {
            let url = root.appendingPathComponent(name)
            let info = try url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey,.isSymbolicLinkKey])
            try require(info.isRegularFile == true && info.isSymbolicLink != true && (info.fileSize ?? Int.max) <= cap, "Invalid or oversized kernel response.")
            return try Data(contentsOf:url)
        }
        let reply = try JSONDecoder().decode(KernelReply.self,from:read("output.json",cap:36*1024*1024))
        if let problem = reply.error { throw StudioError(problem) }
        return (reply,plan.instances.isEmpty || plan.inspectionPairs != nil ? nil : try read("geometry.step",cap:100*1024*1024))
        #else
        throw StudioError(missing)
        #endif
    }
}
