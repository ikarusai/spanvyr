import Foundation
import CoreGraphics
import Metal
import simd

@MainActor
final class MetalEngine {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let surface, lines, sky, shadow: MTLRenderPipelineState
    private let depthState, overlayState: MTLDepthStencilState
    private let shadowMap: MTLTexture
    private var color: MTLTexture?
    private var resolve: MTLTexture?
    private var depth: MTLTexture?
    private let samples: Int
    private var faceBuffer, edgeBuffer: MTLBuffer?
    private var faceCount = 0, edgeCount = 0
    private var cached: BatchKey?
    private var bounds = Bounds()
    private var lastPlane: CutPlane?

    init() throws {
        guard let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue() else {
            throw StudioError("A Metal graphics device is required for this viewport.")
        }
        self.device = gpu
        self.queue = queue
        let n = gpu.supportsTextureSampleCount(4) ? 4 : 1
        samples = n
        let library = try gpu.makeLibrary(source: Shaders.metal, options: nil)
        func pipeline(_ vertex: String, _ fragment: String, depthOnly: Bool = false, blend: Bool = false) throws -> MTLRenderPipelineState {
            let desc = MTLRenderPipelineDescriptor()
            desc.label = fragment
            desc.vertexFunction = library.makeFunction(name: vertex)
            desc.fragmentFunction = library.makeFunction(name: fragment)
            desc.depthAttachmentPixelFormat = .depth32Float
            desc.rasterSampleCount = depthOnly ? 1 : n
            if !depthOnly, let attachment = desc.colorAttachments[0] {
                attachment.pixelFormat = .bgra8Unorm
                attachment.isBlendingEnabled = blend
                attachment.sourceRGBBlendFactor = .sourceAlpha
                attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            }
            return try gpu.makeRenderPipelineState(descriptor: desc)
        }
        surface = try pipeline("projectVertex","surface")
        lines = try pipeline("projectVertex","edge",blend: true)
        sky = try pipeline("fullScreen","space")
        shadow = try pipeline("fromSun","cast",depthOnly: true)
        let state = MTLDepthStencilDescriptor()
        state.depthCompareFunction = .lessEqual
        state.isDepthWriteEnabled = true
        guard let z = gpu.makeDepthStencilState(descriptor: state) else { throw StudioError("Depth testing unavailable.") }
        depthState = z
        state.isDepthWriteEnabled = false
        guard let edgeZ = gpu.makeDepthStencilState(descriptor: state) else { throw StudioError("Edge depth test unavailable.") }
        overlayState = edgeZ
        let map = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 1536, height: 1536, mipmapped: false)
        map.usage = [.renderTarget, .shaderRead]
        map.storageMode = .private
        guard let image = gpu.makeTexture(descriptor: map) else { throw StudioError("Shadow texture unavailable.") }
        shadowMap = image
    }

    private func allocate(_ w: Int, _ h: Int) throws {
        if resolve?.width == w && resolve?.height == h && color != nil && depth != nil { return }
        func texture(_ format: MTLPixelFormat, cpu: Bool = false) -> MTLTexture? {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
            descriptor.usage = [.renderTarget]
            descriptor.storageMode = cpu ? .shared : .private
            if !cpu && samples > 1 {
                descriptor.textureType = .type2DMultisample
                descriptor.sampleCount = samples
            }
            return device.makeTexture(descriptor: descriptor)
        }
        resolve = texture(.bgra8Unorm, cpu: true)
        color = samples == 1 ? resolve : texture(.bgra8Unorm)
        depth = texture(.depth32Float)
        try require(resolve != nil && color != nil && depth != nil, "Insufficient video memory for this image.")
    }

    private func prepare(_ scene: Scene, selection: UUID?, mode: RenderMode) throws -> Bool {
        let key = BatchKey(generation: scene.generation, selection: selection, mode: mode)
        if key == cached { return false }
        let batch = RenderBatch(scene: scene, selection: selection, mode: mode)
        func buffer(_ data: [StudioVertex]) throws -> MTLBuffer? {
            if data.isEmpty { return nil }
            guard let b = device.makeBuffer(bytes: data, length: data.count * MemoryLayout<StudioVertex>.stride,
                                             options: .storageModeShared) else { throw StudioError("Cannot allocate the geometry buffer.") }
            return b
        }
        let newFaces = try buffer(batch.faces), newEdges = try buffer(batch.lines)
        faceBuffer = newFaces
        edgeBuffer = newEdges
        faceCount = batch.faces.count
        edgeCount = batch.lines.count
        cached = key
        bounds = batch.bounds
        return true
    }

    func image(scene: Scene, selection: UUID?, camera: Camera, config: DisplaySettings, dark: Bool,
               size: V2, pixelRatio: Double = 1) throws -> CGImage {
        try require(size.finite && size.x >= 1 && size.y >= 1 && size.x <= 32768 && size.y <= 32768,
                    "Viewport outside supported size.")
        let ratio = min(pixelRatio.clamped(0.1, 3), 4096 / max(size.x,size.y), sqrt(6_000_000 / (size.x*size.y)))
        let w = max(1, Int((size.x*ratio).rounded())), h = max(1, Int((size.y*ratio).rounded()))
        try allocate(w,h)
        let updated = try prepare(scene, selection: selection, mode: config.mode)
        guard let command = queue.makeCommandBuffer(), let output = resolve else { throw StudioError("Metal commands unavailable.") }
        var uniforms = Uniforms(lens: camera.lens(size), bounds: bounds, config: config, dark: dark, pixels: V2(Double(w),Double(h)))
        let stride = MemoryLayout<Uniforms>.stride
        if updated || lastPlane != config.cut {
            let pass = MTLRenderPassDescriptor()
            pass.depthAttachment.texture = shadowMap
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.clearDepth = 1
            pass.depthAttachment.storeAction = .store
            guard let e = command.makeRenderCommandEncoder(descriptor: pass) else { throw StudioError("Shadow pass failed.") }
            e.setRenderPipelineState(shadow)
            e.setDepthStencilState(depthState)
            e.setVertexBytes(&uniforms, length: stride, index: 1)
            e.setFragmentBytes(&uniforms, length: stride, index: 1)
            if let faceBuffer {
                e.setVertexBuffer(faceBuffer, offset: 0, index: 0)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: faceCount)
            }
            e.endEncoding()
            lastPlane = config.cut
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = color
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = samples == 1 ? .store : .multisampleResolve
        if samples > 1 { pass.colorAttachments[0].resolveTexture = output }
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare
        guard let e = command.makeRenderCommandEncoder(descriptor: pass) else { throw StudioError("Viewport encoder unavailable.") }
        e.setRenderPipelineState(sky)
        e.setVertexBytes(&uniforms, length: stride, index: 1)
        e.setFragmentBytes(&uniforms, length: stride, index: 1)
        e.setFragmentTexture(shadowMap, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        if let faceBuffer, config.mode != .wire {
            e.setRenderPipelineState(surface)
            e.setDepthStencilState(depthState)
            e.setVertexBuffer(faceBuffer, offset: 0, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: faceCount)
        }
        if let edgeBuffer {
            e.setRenderPipelineState(lines)
            e.setDepthStencilState(overlayState)
            e.setVertexBuffer(edgeBuffer, offset: 0, index: 0)
            e.drawPrimitives(type: .line, vertexStart: 0, vertexCount: edgeCount)
        }
        e.endEncoding()
        command.commit()
        command.waitUntilCompleted()
        if let error = command.error { cached = nil; throw error }

        let row = w * 4
        var data = Data(count: h * row)
        data.withUnsafeMutableBytes { bytes in
            if let pointer = bytes.baseAddress { output.getBytes(pointer, bytesPerRow: row, from: MTLRegionMake2D(0,0,w,h), mipmapLevel: 0) }
        }
        let bitmap = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        guard let provider = CGDataProvider(data: data as CFData),
              let result = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
                                  space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: bitmap), provider: provider, decode: nil,
                                  shouldInterpolate: true, intent: .defaultIntent) else { throw StudioError("Cannot read back the viewport.") }
        return result
    }
}
