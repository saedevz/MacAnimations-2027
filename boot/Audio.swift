import Foundation
// Original score, synthesized from scratch. Hit lands at 4.55 s, matching HIT in the shader.
func synthesizeScore(to url: URL) throws {
    let sr = 44100.0, dur = 10.6, n = Int(sr * dur), hit = 4.55, tau = 2 * Double.pi
    var L = [Double](repeating: 0, count: n), R = L, sL = L, sR = L
    var rng = SeededRNG(s: 7)
    func ss(_ a: Double, _ b: Double, _ x: Double) -> Double { let k = min(max((x - a) / (b - a), 0), 1); return k * k * (3 - 2 * k) }
    func mid(_ m: Double) -> Double { 440 * pow(2, (m - 69) / 12) }
    // detuned, softly filtered pad voice
    func pad(_ m: Double, _ t0: Double, _ t1: Double, _ att: Double, _ rel: Double, _ g: Double, bright: Double, pan: Double) {
        let f = mid(m)
        for v in 0..<3 {
            let fd = f * pow(2, (Double(v) - 1) * 7 / 1200); let ph0 = Double.random(in: 0..<1, using: &rng)
            let vp = min(max(pan + (Double(v) - 1) * 0.35, 0), 1)
            for i in Int(t0 * sr)..<min(n, Int((t1 + rel) * sr)) {
                let t = Double(i) / sr; let e = ss(t0, t0 + att, t) * (1 - ss(t1, t1 + rel, t))
                let ph = tau * (fd * t + ph0) + 0.12 * sin(tau * 4.6 * t + Double(v)); var s = 0.0
                let b = bright * (0.5 + 0.5 * e)
                var amp = 1.0; for k in 1...6 { s += amp * sin(ph * Double(k)) / Double(k); amp *= b }
                let x = s * e * g; L[i] += x * (1 - vp); R[i] += x * vp; sL[i] += x * 0.35 * (1 - vp); sR[i] += x * 0.35 * vp
            }
        }
    }
    func bell(_ m: Double, _ t0: Double, _ g: Double, _ pan: Double, decay: Double = 1.6) {
        let f = mid(m); let s0 = Int(t0 * sr)
        for i in s0..<min(n, s0 + Int(decay * 3 * sr)) {
            let t = Double(i - s0) / sr; let e = exp(-t / decay * 2.4) * min(t / 0.003, 1)
            let x = g * e * (sin(tau * f * t + 1.6 * exp(-t * 7) * sin(tau * f * 3.01 * t)) + 0.3 * exp(-t * 5) * sin(tau * f * 5.4 * t))
            L[i] += x * (1 - pan) * 0.7; R[i] += x * pan * 0.7; sL[i] += x * (1 - pan) * 0.7; sR[i] += x * pan * 0.7
        }
    }
    // Act 1: D minor darkness
    for (m, p) in [(26.0, 0.5), (38, 0.5), (45, 0.3), (50, 0.7)] { pad(m, 0.1, 4.25, 2.6, 0.2, 0.10, bright: 0.45, pan: p) }
    for (m, p) in [(53.0, 0.2), (57, 0.8), (64, 0.5)] { pad(m, 1.5, 4.25, 2.3, 0.2, 0.055, bright: 0.5, pan: p) }
    for (i, m) in [74.0, 81, 77, 86, 84, 89].enumerated() { bell(m, 0.6 + Double(i) * 0.21, 0.085, i % 2 == 0 ? 0.25 : 0.75) }
    for (i, m) in [62.0, 69, 74, 77, 76, 81, 86, 89, 88, 93, 98, 101].enumerated() { bell(m, 1.95 + Double(i) * 0.165, 0.05 + 0.004 * Double(i), 0.2 + 0.6 * Double(i % 3) / 2, decay: 1.0) }
    for (i, b) in [2.0, 2.75, 3.35, 3.75, 4.02, 4.2].enumerated() { // quickening heartbeat
        let s0 = Int(b * sr); var ph = 0.0
        for j in 0..<Int(0.4 * sr) where s0 + j < n { let t = Double(j) / sr; ph += tau * (42 + 60 * exp(-t * 28)) / sr
            let x = sin(ph) * exp(-t * 11) * (0.28 + 0.05 * Double(i)); L[s0 + j] += x; R[s0 + j] += x } }
    // noise: riser, impact, shine sweeps (state-variable band-pass)
    func noise(_ t0: Double, _ t1: Double, _ g: Double, q: Double, f: (Double) -> Double, e: (Double) -> Double) {
        var a = [0.0, 0.0], b = [0.0, 0.0]
        for i in Int(t0 * sr)..<min(n, Int(t1 * sr)) { let x = (Double(i) / sr - t0) / (t1 - t0); let c = 2 * sin(.pi * min(f(x), 7000) / sr)
            for ch in 0..<2 { let w = Double.random(in: -1...1, using: &rng); a[ch] += c * b[ch]; let hp = w - a[ch] - q * b[ch]; b[ch] += c * hp
                let y = b[ch] * g * e(x); if ch == 0 { L[i] += y; sL[i] += y * 0.4 } else { R[i] += y; sR[i] += y * 0.4 } } } }
    noise(2.6, 4.47, 0.30, q: 0.35, f: { 200 * pow(24, $0) }, e: { pow($0, 2.6) * (1 - ss(0.97, 1, $0)) })
    noise(hit, hit + 1.8, 0.55, q: 0.8, f: { 5200 * pow(0.03, $0) + 90 }, e: { exp(-$0 * 6) })
    noise(6.5, 7.8, 0.10, q: 0.3, f: { 2200 + 4500 * $0 }, e: { sin(.pi * $0) * sin(.pi * $0) })
    noise(7.95, 9.1, 0.08, q: 0.3, f: { 2600 + 4300 * $0 }, e: { sin(.pi * $0) * sin(.pi * $0) })
    var ph = 0.0 // sub drop
    for i in Int(hit * sr)..<n { let t = Double(i) / sr - hit; ph += tau * (34 + 75 * exp(-t * 7)) / sr
        let x = tanh(1.6 * sin(ph)) * exp(-t * 1.9) * 0.62; L[i] += x; R[i] += x }
    for (m, p) in [(38.0, 0.5), (50, 0.3), (57, 0.7), (62, 0.5), (74, 0.4)] { bell(m, hit, 0.13, p, decay: 2.8) }
    // Act 2: opens into D major
    for (m, p) in [(38.0, 0.5), (45, 0.35), (50, 0.65), (57, 0.25), (62, 0.75), (66, 0.4), (69, 0.6), (76, 0.5)] {
        pad(m, 4.7, 8.7, 1.1, 1.6, 0.060, bright: 0.55, pan: p) }
    for (i, m) in [62.0, 66, 69, 74, 76, 78, 81, 86, 88, 90, 93].enumerated() { bell(m, 5.2 + Double(i) * 0.115, 0.075, 0.15 + 0.07 * Double(i), decay: 1.5) }
    for (m, t) in [(86.0, 6.7), (90, 6.82), (93, 6.94), (98, 7.06), (93, 8.1), (98, 8.22), (102, 8.34)] { bell(m, t, 0.06, 0.5 + 0.3 * sin(t * 9), decay: 1.8) }
    // Schroeder hall
    func hall(_ x: [Double], _ off: Int) -> [Double] {
        var o = [Double](repeating: 0, count: n)
        for d0 in [1687, 1931, 2053, 2251, 2399, 2647] { let d = d0 + off; var b = [Double](repeating: 0, count: d), k = 0, lp = 0.0
            for i in 0..<n { let y = b[k]; lp = y * 0.72 + lp * 0.28; b[k] = x[i] + lp * 0.86; o[i] += y / 6; k = (k + 1) % d } }
        for d0 in [347, 113] { let d = d0 + off / 3; var b = [Double](repeating: 0, count: d), k = 0
            for i in 0..<n { let y = b[k], v = o[i] + y * 0.6; b[k] = v; o[i] = y - v * 0.6; k = (k + 1) % d } }
        return o
    }
    let hL = hall(sL, 0), hR = hall(sR, 37); var peak = 0.0
    for i in 0..<n { let t = Double(i) / sr; let duck = 1 - 0.8 * ss(4.40, 4.50, t) * (1 - ss(4.545, 4.55, t)) // breath before the hit
        let f = min(t / 0.02, 1) * (1 - ss(9.1, 10.5, t))
        L[i] = tanh((L[i] + hL[i] * 0.9) * 1.1 * duck) * f; R[i] = tanh((R[i] + hR[i] * 0.9) * 1.1 * duck) * f
        peak = max(peak, abs(L[i]), abs(R[i])) }
    let g = 0.84 / max(peak, 1e-6)
    var d = Data(); func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
    func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
    d.append(contentsOf: "RIFF".utf8); u32(36 + n * 4); d.append(contentsOf: "WAVEfmt ".utf8); u32(16); u16(1); u16(2); u32(44100); u32(176400); u16(4); u16(16)
    d.append(contentsOf: "data".utf8); u32(n * 4)
    for i in 0..<n { for v in [L[i], R[i]] { u16(Int(UInt16(bitPattern: Int16(v * g * 32767)))) } }
    try d.write(to: url)
    let rms = sqrt(zip(L, R).reduce(0) { $0 + ($1.0 * $1.0 + $1.1 * $1.1) / 2 } / Double(n)) * g
    print("audio ok: raw peak \(peak), rms \(rms), finite \(L.allSatisfy(\.isFinite) && R.allSatisfy(\.isFinite))")
}
