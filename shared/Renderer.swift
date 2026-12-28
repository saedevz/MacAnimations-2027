import AppKit
import Metal
import MetalPerformanceShaders

struct Uniforms { var t: Float; var asp: Float; var px: Float; var seed: Float = 0
    var res: SIMD2<Float>; var pad: SIMD2<Float> = .zero }
struct Particle { var target: SIMD2<Float>; var aux: SIMD2<Float>; var rnd: SIMD4<Float> }

struct SeededRNG: RandomNumberGenerator {
    var s: UInt64
    mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
}
struct RenderError: Error, CustomStringConvertible { let description: String }

final class Renderer {
    let device: MTLDevice, queue: MTLCommandQueue
    private let bgP, sceneP, partP, brightP, finalP: MTLRenderPipelineState
    private let bg, scene, b0, b1, b2, text, textBlur: MTLTexture
    private let blurS, blurL: MPSImageGaussianBlur
    private let particles: MTLBuffer, particleCount: Int
    let w: Int, h: Int

    init(device: MTLDevice, width: Int, height: Int, line1: String, line2: String) throws {
        self.device = device; w = width; h = height
        guard let q = device.makeCommandQueue() else { throw RenderError(description: "no command queue") }
        queue = q
        let lib = try device.makeLibrary(source: shaderSource, options: nil)
        func pipe(_ v: String, _ f: String, _ fmt: MTLPixelFormat, add: Bool = false) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: v); d.fragmentFunction = lib.makeFunction(name: f)
            let c = d.colorAttachments[0]!; c.pixelFormat = fmt
            if add { c.isBlendingEnabled = true; c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .one
                c.sourceAlphaBlendFactor = .zero; c.destinationAlphaBlendFactor = .one }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        bgP = try pipe("fsq", "bgF", .rgba16Float); sceneP = try pipe("fsq", "sceneF", .rgba16Float)
        partP = try pipe("partV", "partF", .rgba16Float, add: true)
        brightP = try pipe("fsq", "brightF", .rgba16Float); finalP = try pipe("fsq", "finalF", .bgra8Unorm)
        func tex(_ w: Int, _ h: Int, _ f: MTLPixelFormat, cpu: Bool = false) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: max(w, 1), height: max(h, 1), mipmapped: false)
            d.usage = cpu ? [.shaderRead] : [.renderTarget, .shaderRead, .shaderWrite]
            d.storageMode = cpu ? .managed : .private
            guard let t = device.makeTexture(descriptor: d) else { throw RenderError(description: "texture allocation failed") }
            return t
        }
        bg = try tex(w / 3, h / 3, .rgba16Float); scene = try tex(w, h, .rgba16Float)
        b0 = try tex(w / 4, h / 4, .rgba16Float); b1 = try tex(w / 4, h / 4, .rgba16Float); b2 = try tex(w / 4, h / 4, .rgba16Float)
        text = try tex(w, h, .r8Unorm, cpu: true); textBlur = try tex(w, h, .r8Unorm)
        blurS = MPSImageGaussianBlur(device: device, sigma: Float(h) / 4 * 0.007)
        blurL = MPSImageGaussianBlur(device: device, sigma: Float(h) / 4 * 0.045)
        blurS.edgeMode = .clamp; blurL.edgeMode = .clamp

        // Lettering in the system font (San Francisco)
        var px = [UInt8](repeating: 0, count: w * h)
        px.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            func draw(_ s: String, _ weight: NSFont.Weight, widthFrac: CGFloat, maxH: CGFloat, centerY: CGFloat, kern: CGFloat) {
                func attr(_ size: CGFloat) -> NSAttributedString { NSAttributedString(string: s, attributes: [
                    .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor.white, .kern: size * kern]) }
                let probe = attr(100).size()
                let size = min(CGFloat(width) * widthFrac / max(probe.width, 1) * 100, CGFloat(height) * maxH)
                let a = attr(size), b = a.size()
                a.draw(at: NSPoint(x: (CGFloat(width) - b.width + size * kern) / 2, y: CGFloat(height) * centerY - b.height / 2))
            }
            draw(line1, .medium, widthFrac: 0.30, maxH: 0.062, centerY: 0.555, kern: 0.02)
            draw(line2, .bold, widthFrac: 0.74, maxH: 0.16, centerY: 0.435, kern: -0.015)
            NSGraphicsContext.restoreGraphicsState()
        }
        text.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: px, bytesPerRow: w)

        var rng = SeededRNG(s: 2020)
        var lit: [Int32] = []
        for i in stride(from: 0, to: px.count, by: 3) where px[i] > 140 { lit.append(Int32(i)) }
        let asp = Float(w) / Float(h), forged = 15000, embers = 2600, glints = 34
        func r() -> Float { Float.random(in: 0..<1, using: &rng) }
        var ps: [Particle] = []; ps.reserveCapacity(forged + embers + glints)
        for i in 0..<(forged + embers + glints) {
            let kind: Float = i < forged ? 0 : (i < forged + embers ? 1 : 2)
            var tg = SIMD2<Float>(0, -0.1)
            if let k = lit.randomElement(using: &rng) {
                tg = SIMD2((Float(Int(k) % w) / Float(w) * 2 - 1) * asp, 1 - Float(Int(k) / w) / Float(h) * 2) }
            ps.append(Particle(target: tg, aux: SIMD2(kind, 0), rnd: SIMD4(r(), r(), r(), r())))
        }
        particleCount = ps.count
        guard let buf = device.makeBuffer(bytes: ps, length: MemoryLayout<Particle>.stride * ps.count, options: .storageModeShared),
              let cb = q.makeCommandBuffer() else { throw RenderError(description: "buffer allocation failed") }
        particles = buf
        MPSImageGaussianBlur(device: device, sigma: Float(h) * 0.0030).encode(commandBuffer: cb, sourceTexture: text, destinationTexture: textBlur)
        cb.commit()
    }

    func encode(_ cb: MTLCommandBuffer, to out: MTLTexture, time: Double) {
        var u = Uniforms(t: Float(time), asp: Float(w) / Float(h), px: 2 / Float(h), res: SIMD2(Float(w), Float(h)))
        func pass(_ target: MTLTexture, _ body: (MTLRenderCommandEncoder) -> Void) {
            let d = MTLRenderPassDescriptor(); d.colorAttachments[0].texture = target
            d.colorAttachments[0].loadAction = .dontCare; d.colorAttachments[0].storeAction = .store
            guard let e = cb.makeRenderCommandEncoder(descriptor: d) else { return }
            e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0); body(e); e.endEncoding()
        }
        func tri(_ e: MTLRenderCommandEncoder, _ p: MTLRenderPipelineState, _ t: [MTLTexture]) {
            e.setRenderPipelineState(p); for (i, x) in t.enumerated() { e.setFragmentTexture(x, index: i) }
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        pass(bg) { tri($0, bgP, []) }
        pass(scene) { e in
            tri(e, sceneP, [bg, text, textBlur])
            e.setRenderPipelineState(partP); e.setVertexBuffer(particles, offset: 0, index: 0)
            e.setVertexBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 1)
            e.drawPrimitives(type: .point, vertexStart: 0, vertexCount: particleCount)
        }
        pass(b0) { tri($0, brightP, [scene]) }
        blurS.encode(commandBuffer: cb, sourceTexture: b0, destinationTexture: b1)
        blurL.encode(commandBuffer: cb, sourceTexture: b0, destinationTexture: b2)
        pass(out) { tri($0, finalP, [scene, b1, b2]) }
    }
}
