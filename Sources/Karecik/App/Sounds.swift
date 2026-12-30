import AppKit

/// Sounds are synthesised, so the app ships no audio files.
enum Sounds {
    private static let click = NSSound(data: shutterWave())

    static func shutter() {
        click?.stop()
        click?.play()
    }

    /// Two soft ticks, like a small leaf shutter: a short burst of filtered noise over a low knock.
    nonisolated static func shutterWave(rate: Int = 44_100) -> Data {
        let length = rate * 13 / 100
        var samples = [Double](repeating: 0, count: length)
        var noise: UInt64 = 0x9E37_79B9_7F4A_7C15
        for (start, gain, pitch) in [(0.0, 0.55, 190.0), (0.055, 0.34, 150.0)] {
            let first = Int(start * Double(rate))
            var smooth = 0.0, slow = 0.0
            for i in 0..<(length - first) {
                let t = Double(i) / Double(rate)
                noise ^= noise << 13; noise ^= noise >> 7; noise ^= noise << 17
                let white = Double(noise % 2000) / 1000 - 1
                // Band limited: keeps the crispness, loses the hiss.
                smooth += (white - smooth) * 0.45
                slow += (smooth - slow) * 0.08
                let attack = min(t / 0.0008, 1)
                let tick = (smooth - slow) * exp(-t / 0.006)
                let knock = sin(2 * .pi * pitch * t) * exp(-t / 0.012) * 0.45
                samples[first + i] += (tick + knock) * attack * gain
            }
        }
        // Ends at zero so playback does not pop.
        let fade = rate / 100
        for i in 0..<fade { samples[length - 1 - i] *= Double(i) / Double(fade) }

        var data = Data("RIFF".utf8)
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        append(UInt32(36 + length * 2))
        data.append(Data("WAVEfmt ".utf8))
        append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate * 2)); append(UInt16(2)); append(UInt16(16))
        data.append(Data("data".utf8))
        append(UInt32(length * 2))
        for sample in samples { append(Int16(max(-1, min(1, sample * 0.7)) * 32_000)) }
        return data
    }
}
