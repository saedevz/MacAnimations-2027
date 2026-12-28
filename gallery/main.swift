import AppKit
import MetalKit
import SwiftUI
// Modes: none (gallery) | --set N | --make-icon FILE.  Tests: --seconds N
let dev: MTLDevice = { guard let d = MTLCreateSystemDefaultDevice() else { log("no GPU"); exit(0) }; return d }()
let queue: MTLCommandQueue = { guard let q = dev.makeCommandQueue() else { log("no GPU"); exit(0) }; return q }()
let lib = try dev.makeLibrary(source: shaderSource + deskShaders, options: nil)
if let f = argValue("--make-icon") {
    let r = try WallRenderer(queue, lib, width: 824, height: 824, scene: 2); for i in 0..<40 { _ = try capture(queue, 824, 824, i == 39 ? f : nil) { r.encode($0, to: $1, dt: 1 / 30.0, cursor: nil) } }
    let art = NSImage(contentsOf: URL(fileURLWithPath: f))!; let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep); let box = NSRect(x: 100, y: 100, width: 824, height: 824); NSBezierPath(roundedRect: box, xRadius: 185, yRadius: 185).addClip(); art.draw(in: box)
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: f)); exit(0)
}
func apply(_ i: Int) {
    Choice.scene = i
    if NSRunningApplication.runningApplications(withBundleIdentifier: "local.moondesk").isEmpty { // it was quit from the menu bar: bring it back
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/launchctl"); p.arguments = ["kickstart", "gui/\(getuid())/local.moondesk"]; do { try p.run() } catch { log("start: \(error)") } }
    else { DistributedNotificationCenter.default().postNotificationName(Choice.changed, object: nil, userInfo: nil, deliverImmediately: true) }
}
if let n = argValue("--set").flatMap(Int.init), sceneNames.indices.contains(n) { apply(n); RunLoop.main.run(until: Date() + 0.3); print("set to \(sceneNames[n])"); exit(0) }

final class Preview: NSObject, MTKViewDelegate {
    let r: WallRenderer; var frames = 0, calls = 0; nonisolated(unsafe) static var all: [Preview] = []
    init(_ s: Int) throws { r = try WallRenderer(queue, lib, width: 560, height: 350, scene: s); super.init(); Preview.all.append(self) }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in v: MTKView) {
        calls += 1
        guard NSApp.isActive || v.window?.occlusionState.contains(.visible) == true, let d = v.currentDrawable, let cb = queue.makeCommandBuffer() else { return }
        var c: SIMD2<Float>?; if let w = v.window { let m = v.convert(w.mouseLocationOutsideOfEventStream, from: nil), b = v.bounds; if b.contains(m) { c = SIMD2(Float((m.x - b.midX) / b.height * 2), Float((m.y - b.midY) / b.height * 2)) } }
        r.encode(cb, to: d.texture, dt: 1 / Double(v.preferredFramesPerSecond), cursor: c); cb.present(d); cb.commit(); frames += 1
    }
}
final class PassView: MTKView { override func hitTest(_ p: NSPoint) -> NSView? { nil } } // clicks belong to the card
struct Live: NSViewRepresentable { let scene: Int
    func makeCoordinator() -> Preview? { try? Preview(scene) }
    func makeNSView(context: Context) -> MTKView { let v = PassView(frame: .zero, device: dev); v.colorPixelFormat = .bgra8Unorm; v.preferredFramesPerSecond = 20; v.autoResizeDrawable = false; v.drawableSize = CGSize(width: 560, height: 350); v.delegate = context.coordinator; return v }
    func updateNSView(_ v: MTKView, context: Context) {} }
struct Card: View { let i: Int, on: Bool, go: () -> Void; @State private var hot = false; let jade = Color(red: 0.3, green: 1, blue: 0.66)
    var body: some View { Button(action: go) { VStack(alignment: .leading, spacing: 9) {
        Live(scene: i).aspectRatio(1.6, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(on ? jade : .white.opacity(hot ? 0.45 : 0.12), lineWidth: on ? 3 : 1)).shadow(color: on ? jade.opacity(0.35) : .clear, radius: 12)
        HStack(spacing: 6) { Text(sceneNames[i]).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white); Spacer(); if on { Label("On your desktop", systemImage: "checkmark.circle.fill").font(.system(size: 12, weight: .medium)).foregroundStyle(jade) } } }.contentShape(Rectangle()) }
        .buttonStyle(.plain).scaleEffect(hot ? 1.015 : 1).animation(.easeOut(duration: 0.15), value: hot).onHover { hot = $0 }.accessibilityAddTraits(on ? .isSelected : []) } }
struct Gallery: View { @State private var now = Choice.scene
    var body: some View { VStack(alignment: .leading, spacing: 20) { Text("Live Wallpapers").font(.system(size: 26, weight: .bold)).foregroundStyle(.white)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20), count: 3), spacing: 22) { ForEach(sceneNames.indices, id: \.self) { i in Card(i: i, on: now == i) { now = i; apply(i) } } } }
        .padding(28).frame(width: 980).background(Color(red: 0.035, green: 0.045, blue: 0.065)) } }
final class App: NSObject, NSApplicationDelegate { var w: NSWindow!
    func applicationDidFinishLaunching(_ n: Notification) {
        let h = NSHostingView(rootView: Gallery()); w = NSWindow(contentRect: NSRect(origin: .zero, size: h.fittingSize), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        w.title = "Wallpapers"; w.appearance = NSAppearance(named: .darkAqua); w.contentView = h; w.isReleasedWhenClosed = false; w.center(); w.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        if let s = argValue("--seconds").flatMap(Double.init) { DispatchQueue.main.asyncAfter(deadline: .now() + s) { log("window \(self.w.frame.size) occlusion \(self.w.occlusionState.contains(.visible)) onActiveSpace \(self.w.isOnActiveSpace) active \(NSApp.isActive) calls \(Preview.all.map(\.calls)), previews \(Preview.all.map { "\(sceneNames[$0.r.scene]) \($0.frames)f" })"); exit(0) } } }
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { true } }
let app = NSApplication.shared; app.setActivationPolicy(.regular)
let bar = NSMenu(), item = NSMenuItem(), sub = NSMenu(); bar.addItem(item); item.submenu = sub
sub.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"); sub.addItem(withTitle: "Quit Wallpapers", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"); app.mainMenu = bar
let del = App(); app.delegate = del; app.run()
