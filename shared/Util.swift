import AppKit
import Metal
let args = CommandLine.arguments
func flag(_ f: String) -> Bool { args.contains(f) }
func argValue(_ f: String) -> String? { guard let i = args.firstIndex(of: f), i + 1 < args.count else { return nil }; return args[i + 1] }
func log(_ s: String) { FileHandle.standardError.write(Data("\(Date().formatted(date: .omitted, time: .standard)) \(s)\n".utf8)) }
/// Offscreen render, for checking frames and GPU cost without touching the display.
func capture(_ q: MTLCommandQueue, _ w: Int, _ h: Int, _ path: String?, _ body: (MTLCommandBuffer, MTLTexture) -> Void) throws -> Double {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    d.usage = [.renderTarget, .shaderRead]; d.storageMode = .managed
    let out = q.device.makeTexture(descriptor: d)!, cb = q.makeCommandBuffer()!; body(cb, out)
    let b = cb.makeBlitCommandEncoder()!; b.synchronize(resource: out); b.endEncoding(); cb.commit(); cb.waitUntilCompleted(); if let e = cb.error { throw e }
    if let path { var px = [UInt8](repeating: 0, count: w * h * 4); out.getBytes(&px, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path)) }
    return (cb.gpuEndTime - cb.gpuStartTime) * 1000
}
