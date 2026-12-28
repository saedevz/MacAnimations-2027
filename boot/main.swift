import AppKit
import AVFoundation
import MetalKit

// Modes: --login (once per boot) | --play | --frames DIR T... | --bench | --make-audio FILE.   Option: --mute
let line1 = "Welcome to", line2 = "\(Profile.name)\u{2019}s \(Profile.macName)"
let fadeStart = 9.2, total = 10.3

func bootID() -> String? {
    var n = 0; guard sysctlbyname("kern.bootsessionuuid", nil, &n, nil, 0) == 0, n > 1 else { return nil }
    var b = [CChar](repeating: 0, count: n); guard sysctlbyname("kern.bootsessionuuid", &b, &n, nil, 0) == 0 else { return nil }
    return String(cString: b)
}

final class KeyWindow: NSWindow { override var canBecomeKey: Bool { true } }

final class Show: NSObject, NSApplicationDelegate, MTKViewDelegate {
    var windows: [NSWindow] = [], renderer: Renderer?, player: AVAudioPlayer?, audioReady = false
    var start: Double?, skipAt: Double?, launched = CACurrentMediaTime(), frames = 0, slow = 0, last = 0.0, monitor: Any?, done = false
    let inflight = DispatchSemaphore(value: 2)

    func applicationDidFinishLaunching(_ n: Notification) {
        guard let main = NSScreen.screens.first, let dev = MTLCreateSystemDefaultDevice() else { log("no display or GPU"); exit(0) }
        for s in NSScreen.screens { // cover every display immediately
            let w = KeyWindow(contentRect: s.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.setFrame(s.frame, display: true); w.level = .screenSaver; w.backgroundColor = .black; w.isOpaque = true; w.hasShadow = false
            w.animationBehavior = .none; w.isReleasedWhenClosed = false
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            w.orderFrontRegardless(); windows.append(w)
        }
        NSApp.activate(ignoringOtherApps: true); windows[0].makeKeyAndOrderFront(nil); NSCursor.hide()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] e in
            if args.contains(where: { $0.hasPrefix("--test-") }) { log("input type \(e.type.rawValue), \(e.timestamp == 0 ? "simulated" : "real, ignored in tests")"); if e.timestamp != 0 { return nil } }
            self?.skip(); return nil }
        if !flag("--mute"), let url = Bundle.main.url(forResource: "score", withExtension: "wav") {
            DispatchQueue.global(qos: .userInteractive).async { // audio problems can never stall the picture
                let p = try? AVAudioPlayer(contentsOf: url); p?.volume = 0.55; p?.prepareToPlay()
                DispatchQueue.main.async { self.player = p; self.audioReady = true; self.joinAudioLate() } }
        } else { audioReady = true }
        DispatchQueue.main.async {
            let px = main.backingScaleFactor
            do { self.renderer = try Renderer(device: dev, width: Int(main.frame.width * px), height: Int(main.frame.height * px), line1: line1, line2: line2) }
            catch { log("renderer: \(error)"); exit(0) }
            let v = MTKView(frame: NSRect(origin: .zero, size: main.frame.size), device: dev)
            v.colorPixelFormat = .bgra8Unorm; v.framebufferOnly = true; v.preferredFramesPerSecond = 60
            v.autoResizeDrawable = false; v.drawableSize = CGSize(width: self.renderer!.w, height: self.renderer!.h)
            v.clearColor = MTLClearColorMake(0, 0, 0, 1); v.delegate = self
            self.windows[0].contentView = v
        }
    }
    func joinAudioLate() {
        guard let s = start, let p = player, skipAt == nil else { return }
        let t = CACurrentMediaTime() - s; if t < total - 1 { p.currentTime = max(t, 0); p.play() }
    }
    func skip() {
        let now = CACurrentMediaTime(); guard skipAt == nil, let s = start, now - s > 0.5 else { return } // ignore the Return key from the password
        skipAt = now; player?.setVolume(0, fadeDuration: 0.3)
    }
    func finish() {
        guard !done else { return }; done = true
        log(String(format: "done, %d frames, %d slow, %.2fs%@", frames, slow, CACurrentMediaTime() - launched, skipAt == nil ? "" : ", skipped"))
        player?.stop(); NSCursor.unhide(); windows.forEach { $0.orderOut(nil) }; exit(0)
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        guard let r = renderer, !done else { return }
        let now = CACurrentMediaTime()
        if start == nil {
            guard audioReady || now - launched > 1.5 else { return }
            start = now + 0.05; last = now
            if let p = player { p.play(atTime: p.deviceCurrentTime + 0.05) }
        }
        let t = max(now - start!, 0); if now - last > 0.025 { slow += 1 }; last = now
        var alpha = 1 - min(max((t - fadeStart) / (total - fadeStart), 0), 1); alpha = alpha * alpha * (3 - 2 * alpha)
        if let s = skipAt { alpha *= max(0, 1 - (now - s) / 0.35) }
        if t >= total || alpha <= 0 && t > 1 || skipAt != nil && alpha <= 0 { finish(); return }
        if alpha < 1 { windows.forEach { $0.alphaValue = alpha } }
        guard inflight.wait(timeout: .now() + 0.1) == .success else { return }
        guard let d = view.currentDrawable, let cb = r.queue.makeCommandBuffer() else { inflight.signal(); return }
        r.encode(cb, to: d.texture, time: t); let sem = inflight
        cb.addCompletedHandler { _ in sem.signal() }; cb.present(d); cb.commit(); frames += 1
    }
}

func offscreen(_ w: Int, _ h: Int, _ times: [Double], _ dir: String?) throws {
    guard let dev = MTLCreateSystemDefaultDevice() else { throw RenderError(description: "no GPU") }
    let r = try Renderer(device: dev, width: w, height: h, line1: line1, line2: line2)
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    d.usage = [.renderTarget, .shaderRead]; d.storageMode = .managed; let out = dev.makeTexture(descriptor: d)!
    var ms: [(Double, Double)] = []
    for t in times {
        let cb = r.queue.makeCommandBuffer()!; r.encode(cb, to: out, time: t)
        if dir != nil { let b = cb.makeBlitCommandEncoder()!; b.synchronize(resource: out); b.endEncoding() }
        cb.commit(); cb.waitUntilCompleted(); if let e = cb.error { throw e }
        ms.append((t, (cb.gpuEndTime - cb.gpuStartTime) * 1000))
        if let dir {
            var px = [UInt8](repeating: 0, count: w * h * 4); out.getBytes(&px, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
            let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            try NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
                .write(to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "f%05.2f.png", t)))
        }
    }
    let worst = ms.max { $0.1 < $1.1 }!
    print(String(format: "%dx%d: %d frames, avg GPU %.1f ms, worst %.1f ms at t=%.2f", w, h, ms.count, ms.map(\.1).reduce(0, +) / Double(ms.count), worst.1, worst.0))
}

if let i = args.firstIndex(of: "--make-audio"), i + 1 < args.count { try synthesizeScore(to: URL(fileURLWithPath: args[i + 1])); exit(0) }
if let i = args.firstIndex(of: "--frames"), i + 1 < args.count { try offscreen(1280, 800, args[(i + 2)...].compactMap(Double.init), args[i + 1]); exit(0) }
if flag("--bench") { try offscreen(2560, 1600, (0..<206).map { Double($0) * 0.05 }, nil); exit(0) }
if flag("--login") {
    guard let id = bootID() else { exit(0) }
    let d = UserDefaults(suiteName: "local.bootanimation.state")!
    if d.string(forKey: "lastBoot") == id { log("already played this boot"); exit(0) }
    d.set(id, forKey: "lastBoot"); d.synchronize() // recorded before playing, so a failure can never repeat
} else if !flag("--play") { print("usage: BootAnimation --play [--mute]"); exit(0) }

// Independent watchdog: whatever happens, the screen is released.
Thread.detachNewThread { Thread.sleep(forTimeInterval: 16); log("watchdog exit"); _exit(0) }
let app = NSApplication.shared; app.setActivationPolicy(.accessory)
let show = Show(); app.delegate = show;
// Test hooks: a real key event at T seconds, or a deliberately frozen main thread
if let i = args.firstIndex(of: "--test-key"), i + 1 < args.count, let s = Double(args[i + 1]) {
    DispatchQueue.main.asyncAfter(deadline: .now() + s) {
        if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: show.windows[0].windowNumber, context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49) { app.postEvent(e, atStart: false) } }
}
if flag("--test-hang") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { Thread.sleep(forTimeInterval: 600) } }
 app.run()
