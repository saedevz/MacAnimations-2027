import AppKit
import AVFoundation
import IOKit.ps
import MetalKit

func power() -> (ac: Bool, level: Int?) {
    let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
    let ac = (IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?) == kIOPMACPowerKey
    for s in IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef] {
        if let d = IOPSGetPowerSourceDescription(info, s)?.takeUnretainedValue() as? [String: Any], d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
           let c = d[kIOPSCurrentCapacityKey] as? Int, let m = d[kIOPSMaxCapacityKey] as? Int, m > 0 { return (ac, min(max(c * 100 / m, 0), 100)) } }
    return (ac, nil)
}

struct CU { var t, level, px: Float; var pad: Float = 0 }
final class ChargeRenderer {
    let q: MTLCommandQueue, size: Int; private let p, dots: MTLRenderPipelineState, txt: MTLTexture; private var shown = -1
    init(_ q: MTLCommandQueue, _ lib: MTLLibrary, size: Int) throws {
        self.q = q; self.size = size; p = try pipeline(q.device, lib, "fsq", "cF", .bgra8Unorm); dots = try pipeline(q.device, lib, "cDot", "partF", .bgra8Unorm, add: true)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: 320, height: 320, mipmapped: false); d.storageMode = .managed; d.usage = .shaderRead
        guard let t = q.device.makeTexture(descriptor: d) else { throw RenderError(description: "texture") }; txt = t
    }
    private func setText(_ n: Int) {
        guard n != shown else { return }; shown = n; var px = [UInt8](repeating: 0, count: 320 * 320)
        px.withUnsafeMutableBytes { raw in
            guard let c = CGContext(data: raw.baseAddress, width: 320, height: 320, bitsPerComponent: 8, bytesPerRow: 320, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
            let s = NSMutableAttributedString(string: "\(n)", attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 124, weight: .bold), .foregroundColor: NSColor.white])
            s.append(NSAttributedString(string: "%", attributes: [.font: NSFont.systemFont(ofSize: 58, weight: .semibold), .foregroundColor: NSColor(white: 0.75, alpha: 1)]))
            let b = s.size(); s.draw(at: NSPoint(x: 160 - b.width / 2, y: 132 - b.height / 2))
            // lightning bolt
            let v: [(CGFloat, CGFloat)] = [(6, 38), (-16, -4), (-2, -4), (-6, -38), (16, 6), (2, 6)]; let path = NSBezierPath()
            for (i, a) in v.enumerated() { let pt = NSPoint(x: 160 + a.0, y: 252 + a.1); if i == 0 { path.move(to: pt) } else { path.line(to: pt) } }
            path.close(); NSColor.white.setFill(); path.fill(); NSGraphicsContext.restoreGraphicsState()
        }
        txt.replace(region: MTLRegionMake2D(0, 0, 320, 320), mipmapLevel: 0, withBytes: px, bytesPerRow: 320)
    }
    func encode(_ cb: MTLCommandBuffer, to out: MTLTexture, t: Double, level: Int) {
        let x = min(max((t - 0.35) / 1.1, 0), 1); setText(Int((x * x * (3 - 2 * x) * Double(level)).rounded()))
        var u = CU(t: Float(t), level: Float(level) / 100, px: 2 / Float(size)); let d = MTLRenderPassDescriptor()
        d.colorAttachments[0].texture = out; d.colorAttachments[0].loadAction = .clear; d.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0); d.colorAttachments[0].storeAction = .store
        guard let e = cb.makeRenderCommandEncoder(descriptor: d) else { return }
        e.setRenderPipelineState(p); e.setFragmentBytes(&u, length: 16, index: 0); e.setFragmentTexture(txt, index: 0); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.setRenderPipelineState(dots); e.setVertexBytes(&u, length: 16, index: 1); e.drawPrimitives(type: .point, vertexStart: 0, vertexCount: 260); e.endEncoding()
    }
}

final class ChargeOverlay: NSObject, MTKViewDelegate {
    static let length = 3.0
    let panel: NSPanel, view: MTKView, r: ChargeRenderer, level: Int, end: () -> Void; var start: Double?, player: AVAudioPlayer?, frames = 0
    init(_ q: MTLCommandQueue, _ lib: MTLLibrary, level: Int, sound: Bool, end: @escaping () -> Void) throws {
        self.level = level; self.end = end; let s = NSScreen.main ?? NSScreen.screens[0], side: CGFloat = 440
        r = try ChargeRenderer(q, lib, size: Int(side * s.backingScaleFactor))
        panel = NSPanel(contentRect: NSRect(x: s.frame.midX - side / 2, y: s.frame.midY - side / 2, width: side, height: side), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver; panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false; panel.ignoresMouseEvents = true; panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false; panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        view = MTKView(frame: NSRect(x: 0, y: 0, width: side, height: side), device: q.device); super.init()
        view.colorPixelFormat = .bgra8Unorm; view.layer?.isOpaque = false; view.preferredFramesPerSecond = 60; view.autoResizeDrawable = false; view.drawableSize = CGSize(width: r.size, height: r.size); view.delegate = self
        panel.contentView = view
        if sound, let u = Bundle.main.url(forResource: "charge", withExtension: "wav") { player = try? AVAudioPlayer(contentsOf: u); player?.volume = 0.5; player?.prepareToPlay() }
        panel.orderFrontRegardless()
    }
    func close() { view.isPaused = true; view.delegate = nil; panel.orderOut(nil) }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        let now = CACurrentMediaTime(); if start == nil { start = now; player?.play() }; let t = now - start!
        if t > Self.length { close(); end(); return }
        guard let d = view.currentDrawable, let cb = r.q.makeCommandBuffer() else { return }
        r.encode(cb, to: d.texture, t: t, level: level); cb.present(d); cb.commit(); frames += 1
    }
}
