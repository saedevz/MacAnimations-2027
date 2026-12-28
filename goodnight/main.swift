import AppKit
import AVFoundation
import MetalKit
import SwiftUI
// Modes: none (chooser) | --frames DIR | --make-audio FILE | --make-icon FILE.  Tests: --dry-run (never touches power), --choose shutdown|restart|hibernate, --test-key SEC, --mute
let hitAt = 5.2, total = 7.4
/// Real seconds -> boot-scene time: the message forms, then the boot animation runs backwards.
func sceneTime(_ r: Double) -> Double {
    if r < 2.8 { let x = r / 2.8; return 5.1 + 2.5 * (1 - (1 - x) * (1 - x)) }
    if r < hitAt { let x = (r - 2.8) / 2.4; return 7.6 - 3.05 * x * x }
    let x = min((r - hitAt) / 2.0, 1); return 4.549 * (1 - x * (1.12 - 0.12 * x)) }

enum Act: String { case shutdown, restart, hibernate
    var lines: (String, String) { self == .restart ? ("Back in a moment,", Profile.name) : ("Goodnight,", Profile.name) }
    var script: String? { switch self { case .shutdown: return "ignoring application responses\ntell application \"System Events\" to shut down\nend ignoring"; case .restart: return "ignoring application responses\ntell application \"System Events\" to restart\nend ignoring"; case .hibernate: return "ignoring application responses\ntell application \"System Events\" to sleep\nend ignoring" } } }

if let f = argValue("--make-audio") {
    let s = Synth(8.2)
    for (m, p) in [(38.0, 0.5), (45, 0.3), (50, 0.7), (57, 0.35), (62, 0.6), (66, 0.5)] { s.pad(m, 0, 4.4, att: 0.9, rel: 0.8, 0.055, p) }
    for (i, m) in [93.0, 90, 86, 81, 78, 74, 69].enumerated() { s.bell(m, 0.3 + Double(i) * 0.27, 0.09, i % 2 == 0 ? 0.3 : 0.7) }
    s.noise(2.9, hitAt, 0.26, f: { 200 * pow(24, $0) }, e: { pow($0, 2.6) * (1 - s.ss(0.97, 1, $0)) }); s.boom(hitAt, 0.5)
    for (m, p) in [(38.0, 0.5), (45, 0.35), (50, 0.65), (57, 0.5)] { s.pad(m, hitAt, 6.6, att: 0.3, rel: 1.4, 0.05, p) }
    for (i, m) in [74.0, 69, 66, 62, 57, 50].enumerated() { s.bell(m, hitAt + 0.05 + Double(i) * 0.3, 0.09, 0.5 + 0.2 * sin(Double(i) * 2), decay: 2) }
    try s.write(f, peak: 0.8, fade: 1.2); exit(0)
}
if let f = argValue("--make-icon") {
    let n: CGFloat = 1024; let im = NSImage(size: NSSize(width: n, height: n), flipped: false) { _ in
        let box = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
        NSGradient(colors: [NSColor(red: 0.02, green: 0.05, blue: 0.09, alpha: 1), NSColor(red: 0.05, green: 0.17, blue: 0.17, alpha: 1)])!.draw(in: box, angle: 90)
        func ring(_ r: CGFloat, _ w: CGFloat, _ a: CGFloat) { let p = NSBezierPath(ovalIn: NSRect(x: 512 - r, y: 512 - r, width: 2 * r, height: 2 * r)); p.lineWidth = w; NSColor(red: 0.2, green: 1, blue: 0.62, alpha: a).setStroke(); p.stroke() }
        ring(335, 9, 0.9); ring(300, 4, 0.5)
        for i in 0..<24 { let a = CGFloat(i) * .pi / 12, p = NSBezierPath(); p.move(to: NSPoint(x: 512 + 305 * cos(a), y: 512 + 305 * sin(a))); p.line(to: NSPoint(x: 512 + 328 * cos(a), y: 512 + 328 * sin(a))); p.lineWidth = 6; NSColor(red: 0.2, green: 1, blue: 0.62, alpha: 0.7).setStroke(); p.stroke() }
        let c = NSGraphicsContext.current!.cgContext, R: CGFloat = 215; c.saveGState(); let out = CGMutablePath(); out.addRect(CGRect(x: 0, y: 0, width: n, height: n))
        out.addEllipse(in: CGRect(x: 512 + R * 0.40 - R * 0.86, y: 512 + R * 0.14 - R * 0.86, width: R * 1.72, height: R * 1.72)); c.addPath(out); c.clip(using: .evenOdd)
        NSGradient(colors: [NSColor(red: 0.85, green: 0.48, blue: 0.16, alpha: 1), NSColor(red: 1, green: 0.90, blue: 0.62, alpha: 1)])!.draw(in: NSBezierPath(ovalIn: NSRect(x: 512 - R, y: 512 - R, width: 2 * R, height: 2 * R)), angle: 110); c.restoreGState(); return true }
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep); im.draw(in: NSRect(x: 0, y: 0, width: n, height: n))
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: f)); exit(0)
}
if let dir = argValue("--frames") {
    let dev = MTLCreateSystemDefaultDevice()!
    for a in [Act.shutdown, .restart] { let r = try Renderer(device: dev, width: 1280, height: 800, line1: a.lines.0, line2: a.lines.1)
        for t in a == .restart ? [2.7] : [0.3, 1.2, 2.7, 4.2, 5.0, 5.3, 5.8, 6.4, 7.0, 7.35] { _ = try capture(r.queue, 1280, 800, "\(dir)/\(a.rawValue)\(t).png") { r.encode($0, to: $1, time: sceneTime(t)) } } }
    for a in [Act.shutdown, .restart, .hibernate] { var e: NSDictionary?; print(a, "script compiles:", NSAppleScript(source: a.script!)!.compileAndReturnError(&e)) } // compiled only, never run
    try MainActor.assumeIsolated { let ir = ImageRenderer(content: Chooser(pick: { _ in }, cancel: {}).frame(width: 1280, height: 800)); try NSBitmapImageRep(cgImage: ir.cgImage!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/chooser.png")) }
    exit(0)
}

struct Choice: View { let icon: String, title: String, tint: Color, go: () -> Void; @State private var hot = false
    var body: some View { Button(action: go) { VStack(spacing: 16) {
        Image(systemName: icon).font(.system(size: 40, weight: .medium)).foregroundStyle(tint).frame(width: 116, height: 116)
            .background(Circle().fill(.black.opacity(0.45))).overlay(Circle().stroke(tint.opacity(hot ? 1 : 0.45), lineWidth: 2)).shadow(color: tint.opacity(hot ? 0.8 : 0), radius: 22)
        Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white) }.contentShape(Rectangle()) }
        .buttonStyle(.plain).scaleEffect(hot ? 1.07 : 1).animation(.easeOut(duration: 0.15), value: hot).onHover { hot = $0 } } }
struct Chooser: View { let pick: (Act) -> Void, cancel: () -> Void; let gold = Color(red: 1, green: 0.78, blue: 0.42), jade = Color(red: 0.3, green: 1, blue: 0.66), violet = Color(red: 0.72, green: 0.6, blue: 1)
    var body: some View { ZStack { Color.black.opacity(0.62).onTapGesture(perform: cancel)
        VStack(spacing: 46) { Text("Calling it a night?").font(.system(size: 38, weight: .bold)).foregroundStyle(.white)
            HStack(spacing: 64) { Choice(icon: "power", title: "Shut Down", tint: gold) { pick(.shutdown) }; Choice(icon: "arrow.clockwise", title: "Restart", tint: jade) { pick(.restart) }; Choice(icon: "moon.zzz.fill", title: "Hibernate", tint: violet) { pick(.hibernate) } }
            Button("Cancel", action: cancel).buttonStyle(.plain).font(.system(size: 15)).foregroundStyle(.white.opacity(0.7)) } }.ignoresSafeArea() } }

nonisolated(unsafe) var released = false // the screen has been handed back
final class KeyWindow: NSWindow { override var canBecomeKey: Bool { true } }
final class Night: NSObject, NSApplicationDelegate, MTKViewDelegate {
    var wins: [NSWindow] = [], act: Act?, r: Renderer?, start: Double?, player: AVAudioPlayer?, sent = false, slept = false, cancelled = false, frames = 0; let sem = DispatchSemaphore(value: 2)
    func cover(_ s: NSScreen, _ color: NSColor) -> NSWindow { let w = KeyWindow(contentRect: s.frame, styleMask: .borderless, backing: .buffered, defer: false); w.setFrame(s.frame, display: true); w.level = .screenSaver
        w.isOpaque = false; w.backgroundColor = color; w.hasShadow = false; w.animationBehavior = .none; w.isReleasedWhenClosed = false; w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]; return w }
    func applicationDidFinishLaunching(_ n: Notification) {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in guard let self else { return e }
            if self.act == nil { if e.keyCode == 53 { exit(0) }; return e }
            if !e.isARepeat, let s = self.start, CACurrentMediaTime() - s > 0.4 { self.cancel() }; return nil }
        if let a = argValue("--choose").flatMap(Act.init) { pick(a); return }
        guard let s = NSScreen.main else { exit(0) }; let w = cover(s, .clear)
        w.contentView = NSHostingView(rootView: Chooser(pick: { [weak self] in self?.pick($0) }, cancel: { exit(0) })); wins = [w]
        NSApp.activate(ignoringOtherApps: true); w.alphaValue = 0; w.makeKeyAndOrderFront(nil); NSAnimationContext.runAnimationGroup { $0.duration = 0.25; w.animator().alphaValue = 1 }
    }
    func pick(_ a: Act) {
        guard act == nil else { return }; act = a; wins.forEach { $0.orderOut(nil) }; wins = []
        if a.script == nil || flag("--dry-run") { play(); return }
        // Ask for permission now, while the prompt is visible, not behind the animation.
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Library/CoreServices/System Events.app"), configuration: { let c = NSWorkspace.OpenConfiguration(); c.activates = false; return c }()) { _, _ in
            let t = NSAppleEventDescriptor(bundleIdentifier: "com.apple.systemevents"); let e = AEDeterminePermissionToAutomateTarget(t.aeDesc, typeWildCard, typeWildCard, true)
            DispatchQueue.main.async { if e == noErr { self.play() } else { self.fail("Goodnight needs permission to control System Events.", "Turn it on in System Settings → Privacy & Security → Automation, then try again. (code \(e))") } } }
    }
    func fail(_ a: String, _ b: String) { released = true; NSCursor.unhide(); wins.forEach { $0.orderOut(nil) }; let x = NSAlert(); x.messageText = a; x.informativeText = b; NSApp.activate(ignoringOtherApps: true); x.runModal(); exit(0) }
    func play() {
        guard let a = act, let dev = MTLCreateSystemDefaultDevice(), let main = NSScreen.screens.first else { perform(); return }
        // If anything freezes, let go of the screen without touching power.
        Thread.detachNewThread { Thread.sleep(forTimeInterval: 16); if !released { log("watchdog exit"); _exit(0) } }
        wins = NSScreen.screens.map { cover($0, .black) }; wins.forEach { $0.alphaValue = 0; $0.orderFrontRegardless() }
        NSApp.activate(ignoringOtherApps: true); wins[0].makeKeyAndOrderFront(nil); NSCursor.hide()
        let k = main.backingScaleFactor
        do { r = try Renderer(device: dev, width: Int(main.frame.width * k), height: Int(main.frame.height * k), line1: a.lines.0, line2: a.lines.1) } catch { log("renderer: \(error)"); perform(); return }
        let v = MTKView(frame: NSRect(origin: .zero, size: main.frame.size), device: dev); v.colorPixelFormat = .bgra8Unorm; v.preferredFramesPerSecond = 60; v.autoResizeDrawable = false
        v.drawableSize = CGSize(width: r!.w, height: r!.h); v.delegate = self; wins[0].contentView = v
        if !flag("--mute"), let u = Bundle.main.url(forResource: "goodnight", withExtension: "wav") { player = try? AVAudioPlayer(contentsOf: u); player?.volume = 0.55; player?.prepareToPlay() }
    }
    func cancel() { guard !sent, !cancelled else { return }; cancelled = true; log("cancelled, nothing was shut down"); player?.setVolume(0, fadeDuration: 0.25); leave(0.35) }
    func leave(_ d: Double) { NSCursor.unhide(); NSAnimationContext.runAnimationGroup({ $0.duration = d; wins.forEach { $0.animator().alphaValue = 0 } }) { exit(0) } }
    func perform() {
        guard !sent, !cancelled, let a = act else { return }; sent = true; log("animation done, \(frames) frames, action \(a.rawValue)")
        if flag("--dry-run") { log("DRY RUN: nothing sent"); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.leave(0.4) }; return }
        // Stay black briefly, then step aside so any "unsaved changes" question is visible. After Hibernate this runs on wake.
        if a == .hibernate {
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in self.slept = true; log("macOS is going to sleep") }
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { if self.slept { self.leave(0.6) } else { log("sleep did not happen"); self.fail("Your Mac didn\u{2019}t go to sleep.", "macOS ignored the request. You can use Apple menu \u{2192} Sleep instead.") } }
        } else { DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.leave(0.6) } }
        if let s = a.script { var e: NSDictionary?; NSAppleScript(source: s)?.executeAndReturnError(&e); if let e { fail("macOS didn\u{2019}t accept the request.", "\(e[NSAppleScript.errorMessage] ?? e)") } }
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        guard let r, !cancelled, !sent else { return }; let now = CACurrentMediaTime(); if start == nil { start = now; player?.play() }; let t = now - start!
        if t >= total { view.isPaused = true; perform(); return }
        wins.forEach { $0.alphaValue = min(t / 0.5, 1) }
        guard sem.wait(timeout: .now() + 0.1) == .success else { return }
        guard let d = view.currentDrawable, let cb = r.queue.makeCommandBuffer() else { sem.signal(); return }
        r.encode(cb, to: d.texture, time: sceneTime(t)); let s = sem; cb.addCompletedHandler { _ in s.signal() }; cb.present(d); cb.commit(); frames += 1
    }
}
if args.count == 1 { logToFile("goodnight.log") } // keep a record of real runs
let app = NSApplication.shared; app.setActivationPolicy(.regular); let night = Night(); app.delegate = night
if let s = argValue("--test-key").flatMap(Double.init) { DispatchQueue.main.asyncAfter(deadline: .now() + s) {
    if let w = night.wins.first, let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49) { app.postEvent(e, atStart: false) } } }
if flag("--test-hang") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { Thread.sleep(forTimeInterval: 600) } }
app.run()
