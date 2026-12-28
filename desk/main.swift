import AppKit
import MetalKit
// Modes: --run | --login (waits for the boot animation) | --charge N | --frames DIR | --bench | --make-audio FILE.  Options: --mute, --seconds N
if let f = argValue("--make-audio") {
    let s = Synth(3.4); s.noise(0.05, 1.5, 0.10, f: { 500 * pow(9, $0) }, e: { pow($0, 2) * (1 - s.ss(0.94, 1, $0)) })
    for (i, m) in [62.0, 69, 74, 78, 81, 86].enumerated() { s.bell(m, 0.35 + Double(i) * 0.18, 0.12, i % 2 == 0 ? 0.3 : 0.7, decay: 1) }
    for (m, p) in [(74.0, 0.5), (81, 0.3), (86, 0.7), (90, 0.5)] { s.bell(m, 1.45, 0.15, p, decay: 1.8) }
    try s.write(f, peak: 0.7, fade: 1.2); exit(0)
}
let dev: MTLDevice = { guard let d = MTLCreateSystemDefaultDevice() else { log("no GPU"); exit(0) }; return d }()
let queue: MTLCommandQueue = { guard let q = dev.makeCommandQueue() else { log("no GPU"); exit(0) }; return q }()
if args.count < 2 { print("usage: MoonDesk --run | --charge PERCENT"); exit(0) }

final class Desk: NSObject, NSApplicationDelegate {
    var walls: [WallView] = [], lib: MTLLibrary!, overlay: ChargeOverlay?, wasAC = power().ac, status: NSStatusItem?, src: CFRunLoopSource?, pending: DispatchWorkItem?
    func applicationDidFinishLaunching(_ n: Notification) {
        // At login the boot animation has the GPU to itself for its first seconds.
        let wait = flag("--login") && ProcessInfo.processInfo.systemUptime < 180 ? 9.0 : 0
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { self.begin() }
    }
    func begin() {
        DispatchQueue.global(qos: .utility).async {
            do { let l = try dev.makeLibrary(source: shaderSource + deskShaders, options: nil); DispatchQueue.main.async { self.lib = l; self.ready() } }
            catch { log("shaders: \(error)"); exit(0) } }
    }
    func ready() {
        if let c = argValue("--charge") { charge(Int(c) ?? 100) { exit(0) }; return }
        rebuild(); wasAC = power().ac
        NotificationCenter.default.addObserver(self, selector: #selector(screens), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(sceneChanged), name: Choice.changed, object: nil, suspensionBehavior: .deliverImmediately)
        src = IOPSNotificationCreateRunLoopSource({ c in Unmanaged<Desk>.fromOpaque(c!).takeUnretainedValue().powerChanged() }, Unmanaged.passUnretained(self).toOpaque()).takeRetainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
        let st = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength); st.button?.image = NSImage(systemSymbolName: "moon.stars.fill", accessibilityDescription: "Moon wallpaper")
        let m = NSMenu(); for (t, a) in [("Change Wallpaper\u{2026}", #selector(gallery)), ("Preview Charger Animation", #selector(preview)), ("Show or Hide Wallpaper", #selector(toggle)), ("Quit Until Next Login", #selector(quit))] { let i = NSMenuItem(title: t, action: a, keyEquivalent: ""); i.target = self; m.addItem(i) }
        st.menu = m; status = st
        if let s = argValue("--seconds").flatMap(Double.init) { DispatchQueue.main.asyncAfter(deadline: .now() + s) {
            for w in self.walls { log(String(format: "wall %dx%d: %d frames in %.0fs, avg GPU %.2f ms, visible %@, menu bar %@", w.r.w, w.r.h, w.frames, s, w.gpu / Double(max(w.frames, 1)) * 1000, "\(w.window.occlusionState.contains(.visible))", st.button?.effectiveAppearance.name.rawValue ?? "?")) }
            var u = rusage(); getrusage(RUSAGE_SELF, &u); log("cpu \(Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6)s, max memory \(u.ru_maxrss / 1048576) MB"); exit(0) } }
    }
    func rebuild() { walls.forEach { $0.close() }; walls = NSScreen.screens.compactMap { do { return try WallView($0, queue, lib) } catch { log("wall: \(error)"); return nil } } }
    @objc func screens() { pending?.cancel(); let w = DispatchWorkItem { [weak self] in guard let self else { return }
            if self.walls.map({ $0.window.frame }) != NSScreen.screens.map(\.frame), !self.walls.isEmpty { self.rebuild() } }
        pending = w; DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: w) }
    func powerChanged() { let p = power(); defer { wasAC = p.ac }; if p.ac, !wasAC, let l = p.level { log("plugged in at \(l)%"); charge(l) {} } }
    func charge(_ l: Int, _ done: @escaping () -> Void) { guard overlay == nil else { return }
        do { overlay = try ChargeOverlay(queue, lib, level: min(max(l, 0), 100), sound: !flag("--mute")) { [weak self] in log("charge animation done, \(self?.overlay?.frames ?? 0) frames")
            DispatchQueue.main.async { self?.overlay = nil; done() } } } catch { log("charge: \(error)"); done() } }
    @objc func preview() { charge(power().level ?? 100) {} }
    @objc func sceneChanged() { let s = Choice.scene; log("wallpaper: \(sceneNames[s])"); if walls.isEmpty { rebuild() } else { walls.forEach { $0.r.target = s } } }
    @objc func gallery() { NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: NSHomeDirectory() + "/Applications/Wallpapers.app"), configuration: NSWorkspace.OpenConfiguration()) { _, e in if let e { log("gallery: \(e)") } } }
    @objc func toggle() { if walls.isEmpty { rebuild() } else { walls.forEach { $0.close() }; walls = [] } }
    @objc func quit() { exit(0) }
}
if flag("--frames") || flag("--bench") {
    let lib = try dev.makeLibrary(source: shaderSource + deskShaders, options: nil), dir = argValue("--frames")
    for k in sceneNames.indices { let r = try WallRenderer(queue, lib, width: 1920, height: 1200, scene: k); var ms: [Double] = []
        for i in 0..<60 { ms.append(try capture(queue, 1920, 1200, dir != nil && i == 59 ? "\(dir!)/scene\(k).png" : nil) { r.encode($0, to: $1, dt: 1 / 30.0, cursor: i < 30 ? nil : SIMD2(-1.1 + Float(i - 30) * 0.02, 0.35)) }) }
        print(String(format: "%@: avg GPU %.2f ms, worst %.2f ms", sceneNames[k], ms.reduce(0, +) / 60, ms.max()!)) }
    if let dir { let c = try ChargeRenderer(queue, lib, size: 880); for t in [0.4, 0.9, 1.5, 2.1, 2.7] { print("charge t=\(t):", try capture(queue, 880, 880, "\(dir)/charge\(t).png") { c.encode($0, to: $1, t: t, level: 73) }, "ms") } }
    exit(0)
}
let app = NSApplication.shared; app.setActivationPolicy(.accessory); let desk = Desk(); app.delegate = desk; app.run()
