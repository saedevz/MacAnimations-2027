import Foundation
final class Synth {
    let sr = 44100.0, n: Int; var L: [Double], R: [Double], sL: [Double], sR: [Double]; var rng = SeededRNG(s: 11)
    init(_ dur: Double) { n = Int(sr * dur); L = Array(repeating: 0, count: n); R = L; sL = L; sR = L }
    func ss(_ a: Double, _ b: Double, _ x: Double) -> Double { let k = min(max((x - a) / (b - a), 0), 1); return k * k * (3 - 2 * k) }
    func add(_ i: Int, _ x: Double, _ pan: Double, _ send: Double) { L[i] += x * (1 - pan); R[i] += x * pan; sL[i] += x * (1 - pan) * send; sR[i] += x * pan * send }
    func bell(_ m: Double, _ t0: Double, _ g: Double, _ pan: Double, decay: Double = 1.6) {
        let f = 440 * pow(2, (m - 69) / 12), s0 = Int(t0 * sr), w = 2 * Double.pi
        for i in s0..<min(n, s0 + Int(decay * 3 * sr)) { let t = Double(i - s0) / sr
            add(i, g * exp(-t / decay * 2.4) * min(t / 0.003, 1) * (sin(w * f * t + 1.6 * exp(-t * 7) * sin(w * f * 3.01 * t)) + 0.3 * exp(-t * 5) * sin(w * f * 5.4 * t)), pan, 1) }
    }
    func pad(_ m: Double, _ t0: Double, _ t1: Double, att: Double, rel: Double, _ g: Double, _ pan: Double) {
        for v in -1...1 { let f = 440 * pow(2, (m - 69) / 12 + Double(v) * 7 / 1200), p0 = Double(v) * 2.1, vp = min(max(pan + Double(v) * 0.3, 0), 1)
            for i in Int(t0 * sr)..<min(n, Int((t1 + rel) * sr)) { let t = Double(i) / sr, e = ss(t0, t0 + att, t) * (1 - ss(t1, t1 + rel, t)), ph = 2 * .pi * f * t + p0
                add(i, g * e * (sin(ph) + 0.22 * sin(2 * ph) + 0.07 * sin(3 * ph)), vp, 0.4) } }
    }
    func noise(_ t0: Double, _ t1: Double, _ g: Double, f: (Double) -> Double, e: (Double) -> Double) {
        for ch in 0..<2 { var a = 0.0, b = 0.0
            for i in Int(t0 * sr)..<min(n, Int(t1 * sr)) { let x = (Double(i) / sr - t0) / (t1 - t0), c = 2 * sin(.pi * min(f(x), 7000) / sr)
                a += c * b; b += c * (Double.random(in: -1...1, using: &rng) - a - 0.4 * b); add(i, b * g * e(x), Double(ch), 0.4) } }
    }
    func boom(_ t0: Double, _ g: Double) { var ph = 0.0
        for i in Int(t0 * sr)..<n { let t = Double(i) / sr - t0; ph += 2 * .pi * (34 + 75 * exp(-t * 7)) / sr; let x = tanh(1.6 * sin(ph)) * exp(-t * 2.2) * g; L[i] += x; R[i] += x } }
    private func hall(_ x: [Double], _ off: Int) -> [Double] {
        var o = [Double](repeating: 0, count: n)
        for d0 in [1687, 1931, 2053, 2251, 2399, 2647] { var b = [Double](repeating: 0, count: d0 + off), k = 0, lp = 0.0
            for i in 0..<n { let y = b[k]; lp = y * 0.72 + lp * 0.28; b[k] = x[i] + lp * 0.84; o[i] += y / 6; k = (k + 1) % b.count } }
        return o }
    func write(_ path: String, peak target: Double, fade: Double) throws {
        let hL = hall(sL, 0), hR = hall(sR, 37); var peak = 1e-9; let dur = Double(n) / sr
        for i in 0..<n { let f = 1 - ss(dur - fade, dur - 0.02, Double(i) / sr); L[i] = tanh(L[i] + hL[i] * 0.8) * f; R[i] = tanh(R[i] + hR[i] * 0.8) * f; peak = max(peak, abs(L[i]), abs(R[i])) }
        var d = Data(); func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: Int16(v).littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: "RIFF".utf8); u32(36 + n * 4); d.append(contentsOf: "WAVEfmt ".utf8); u32(16); u16(1); u16(2); u32(44100); u32(176400); u16(4); u16(16)
        d.append(contentsOf: "data".utf8); u32(n * 4)
        for i in 0..<n { u16(Int(L[i] / peak * target * 32767)); u16(Int(R[i] / peak * target * 32767)) }
        try d.write(to: URL(fileURLWithPath: path)); print("audio \(path): \(dur)s, raw peak \(peak), finite \(L.allSatisfy(\.isFinite))")
    }
}
