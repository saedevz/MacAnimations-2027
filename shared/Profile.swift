import Foundation
import IOKit
/// Whose Mac this is. Override with: defaults write local.macanimations name "Sam"   (or macName "Spaceship")
enum Profile {
    private static func override(_ key: String, _ env: String) -> String? {
        for v in [ProcessInfo.processInfo.environment[env], UserDefaults(suiteName: "local.macanimations")?.string(forKey: key)] {
            if let t = v?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return String(t.prefix(40)) } }
        return nil
    }
    static let name: String = override("name", "MACANIMATIONS_NAME") ?? NSFullUserName().split(separator: " ").first.map { String($0.prefix(40)) } ?? NSUserName()
    static let macName: String = override("macName", "MACANIMATIONS_MAC") ?? detected
    private static var detected: String {
        // Apple silicon publishes its marketing name, such as "MacBook Air (13-inch, M3, 2024)"
        let e = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        if e != 0 { defer { IOObjectRelease(e) }
            if let d = IORegistryEntryCreateCFProperty(e, "product-name" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Data {
                let s = String(decoding: d.prefix { $0 != 0 }, as: UTF8.self).components(separatedBy: " (")[0]; if !s.isEmpty { return s } } }
        var n = 0; sysctlbyname("hw.model", nil, &n, nil, 0); var b = [CChar](repeating: 0, count: max(n, 1)); sysctlbyname("hw.model", &b, &n, nil, 0); let m = String(cString: b)
        for (k, v) in [("MacBookPro", "MacBook Pro"), ("MacBookAir", "MacBook Air"), ("MacBook", "MacBook"), ("iMacPro", "iMac Pro"), ("iMac", "iMac"), ("Macmini", "Mac mini"), ("MacPro", "Mac Pro")] where m.hasPrefix(k) { return v }
        return "Mac"
    }
}
/// Start-of-run logging for apps opened normally, without a terminal.
func logToFile(_ name: String) { let d = NSHomeDirectory() + "/Library/Logs/MacAnimations"; try? FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true); freopen(d + "/" + name, "a", stderr) }
