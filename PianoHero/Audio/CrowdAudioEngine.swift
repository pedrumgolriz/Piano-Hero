import Foundation
import AVFoundation

/// Procedural, copyright-free crowd reactions synthesized at runtime (no audio files).
/// Ovation (4–5 stars), warm applause (2–3 stars), playful boos (0–1 stars), and a gentle
/// practice chime. Uses its own AVAudioEngine + AVAudioPlayerNode and never throws.
final class CrowdAudioEngine: @unchecked Sendable {
    static let shared = CrowdAudioEngine()

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sampleRate: Double = 44100
    private var format: AVAudioFormat?
    private var attached = false
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private let lock = NSLock()
    private var generation = 0

    private init() {}

    /// 4–5 stars: roaring ovation. 2–3 stars: warm applause. 0–1 stars: crowd boos.
    func playReaction(stars: Int) {
        guard !PianoAudioEngine.shared.isMuted else { return }
        if stars >= 4 {
            play(key: "ovation") { self.makeApplause(duration: 3.2, clapsPerSecond: 26, cheer: 0.55, roar: true) }
        } else if stars >= 2 {
            play(key: "applause") { self.makeApplause(duration: 2.4, clapsPerSecond: 13, cheer: 0.22, roar: false) }
        } else {
            play(key: "boos") { self.makeBoos(duration: 2.2) }
        }
    }

    func playPracticeChime() {
        guard !PianoAudioEngine.shared.isMuted else { return }
        play(key: "chime") { self.makeChime(duration: 1.3) }
    }

    /// Stops any crowd sound immediately (restart, exit to library, leaving the podium).
    func stop() {
        lock.lock()
        generation += 1
        lock.unlock()
        if attached {
            player.stop()
        }
    }

    private func play(key: String, make: @escaping () -> AVAudioPCMBuffer?) {
        lock.lock()
        generation += 1
        let gen = generation
        lock.unlock()

        // Called from the main thread (game engine / views). Buffers are synthesized once and cached.
        lock.lock()
        var buffer = buffers[key]
        lock.unlock()
        if buffer == nil {
            buffer = make()
            if let buffer {
                lock.lock()
                buffers[key] = buffer
                lock.unlock()
            }
        }
        guard let buffer else { return }
        lock.lock()
        let current = generation == gen
        lock.unlock()
        guard current else { return }
        startAndSchedule(buffer)
    }

    private func startAndSchedule(_ buffer: AVAudioPCMBuffer) {
        if !attached {
            guard let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }
            format = fmt
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: fmt)
            engine.mainMixerNode.outputVolume = 0.9
            attached = true
        }
        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                return
            }
        }
        player.stop()
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        player.play()
    }

    // MARK: - Synthesis

    private struct RNG {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / Double(1 << 53)
        }
        mutating func bipolar() -> Double { next() * 2 - 1 }
    }

    private func makeBuffer(duration: Double, render: (Int, inout [Float], inout [Float]) -> Void) -> AVAudioPCMBuffer? {
        guard let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return nil }
        let frames = Int(duration * sampleRate)
        guard let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(frames)) else { return nil }
        buf.frameLength = AVAudioFrameCount(frames)
        guard let ch = buf.floatChannelData else { return nil }
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)
        render(frames, &left, &right)
        // Normalize to a comfortable peak and apply a short fade-in.
        var peak: Float = 0.0001
        for i in 0..<frames { peak = max(peak, max(abs(left[i]), abs(right[i]))) }
        let gain = 0.82 / peak
        let fadeIn = Int(0.02 * sampleRate)
        for i in 0..<frames {
            let f = i < fadeIn ? Float(i) / Float(max(1, fadeIn)) : 1
            ch[0][i] = left[i] * gain * f
            ch[1][i] = right[i] * gain * f
        }
        return buf
    }

    /// One-pole band-pass-ish filter state.
    private struct BP {
        var lp1: Double = 0
        var lp2: Double = 0
        mutating func process(_ x: Double, lowCoef: Double, highCoef: Double) -> Double {
            lp1 += lowCoef * (x - lp1)
            lp2 += highCoef * (x - lp2)
            return lp1 - lp2
        }
    }

    private func makeApplause(duration: Double, clapsPerSecond: Double, cheer: Double, roar: Bool) -> AVAudioPCMBuffer? {
        makeBuffer(duration: duration) { frames, left, right in
            var rng = RNG(state: roar ? 0xA11CE : 0xB0B)
            let sr = self.sampleRate
            // Crowd bed: band-passed noise with a swell.
            var bedL = BP()
            var bedR = BP()
            for i in 0..<frames {
                let t = Double(i) / sr
                let env = Self.swell(t: t, duration: duration, attack: roar ? 0.35 : 0.25)
                let sweep = roar ? (0.10 + 0.10 * min(1, t / 1.2)) : 0.08
                let l = bedL.process(rng.bipolar(), lowCoef: sweep + 0.06, highCoef: 0.012)
                let r = bedR.process(rng.bipolar(), lowCoef: sweep + 0.06, highCoef: 0.012)
                left[i] += Float(l * env * cheer * 1.6)
                right[i] += Float(r * env * cheer * 1.6)
                if roar {
                    // Celebratory sparkle: occasional bright whistles.
                    let whistle = sin(2 * .pi * (1800 + 500 * sin(t * 5.0)) * t) * 0.05 * env * max(0, sin(t * 2.1))
                    left[i] += Float(whistle)
                    right[i] += Float(whistle * 0.8)
                }
            }
            // Hand claps: short band-passed noise bursts, randomized timing, pan and tone.
            let clapCount = Int(duration * clapsPerSecond)
            for c in 0..<clapCount {
                let start = 0.05 + rng.next() * (duration - 0.35)
                let startFrame = Int(start * sr)
                let pan = rng.next()
                let amp = 0.35 + rng.next() * 0.65
                let decay = 0.018 + rng.next() * 0.035
                let tone = 0.18 + rng.next() * 0.30
                let envScale = Self.swell(t: start, duration: duration, attack: 0.3)
                var bp = BP()
                let len = Int(decay * 6 * sr)
                for k in 0..<len {
                    let idx = startFrame + k
                    if idx >= frames { break }
                    let t = Double(k) / sr
                    let e = exp(-t / decay) * (1 - exp(-t / 0.0012))
                    let v = bp.process(rng.bipolar(), lowCoef: tone, highCoef: 0.05) * e * amp * envScale
                    // Slight extra attack click
                    let click = (k < 12) ? rng.bipolar() * 0.25 * amp * envScale : 0
                    let s = Float(v * 2.2 + click)
                    left[idx] += s * Float(sqrt(1 - pan))
                    right[idx] += s * Float(sqrt(pan))
                }
                _ = c
            }
        }
    }

    private func makeBoos(duration: Double) -> AVAudioPCMBuffer? {
        makeBuffer(duration: duration) { frames, left, right in
            var rng = RNG(state: 0xB00)
            let sr = self.sampleRate
            let voices: [(f: Double, detune: Double, pan: Double)] = [
                (168, 1.000, 0.30), (196, 1.012, 0.50), (228, 0.985, 0.70), (184, 1.006, 0.42), (212, 0.994, 0.60)
            ]
            var phases = [Double](repeating: 0, count: voices.count)
            var murmurL = BP()
            var murmurR = BP()
            for i in 0..<frames {
                let t = Double(i) / sr
                let env = Self.swell(t: t, duration: duration, attack: 0.28)
                // Descending pitch bend over the boo.
                let bend = 1.0 - 0.16 * min(1, t / duration)
                let vibrato = 1.0 + 0.018 * sin(2 * .pi * 5.2 * t)
                var l = 0.0
                var r = 0.0
                for v in voices.indices {
                    let f = voices[v].f * voices[v].detune * bend * vibrato
                    phases[v] += 2 * .pi * f / sr
                    let ph = phases[v]
                    // Vowel "oo": strong fundamental + soft 2nd/3rd harmonics.
                    let s = sin(ph) + 0.32 * sin(2 * ph) + 0.10 * sin(3 * ph)
                    l += s * (1 - voices[v].pan)
                    r += s * voices[v].pan
                }
                let mL = murmurL.process(rng.bipolar(), lowCoef: 0.05, highCoef: 0.006)
                let mR = murmurR.process(rng.bipolar(), lowCoef: 0.05, highCoef: 0.006)
                left[i] = Float((l * 0.16 + mL * 0.5) * env)
                right[i] = Float((r * 0.16 + mR * 0.5) * env)
            }
        }
    }

    private func makeChime(duration: Double) -> AVAudioPCMBuffer? {
        makeBuffer(duration: duration) { frames, left, right in
            let sr = self.sampleRate
            let notes: [(f: Double, at: Double)] = [(659.25, 0.0), (830.61, 0.16), (987.77, 0.32)]
            for i in 0..<frames {
                let t = Double(i) / sr
                var s = 0.0
                for n in notes where t >= n.at {
                    let lt = t - n.at
                    let e = exp(-lt / 0.38) * min(1, lt / 0.008)
                    s += (sin(2 * .pi * n.f * lt) + 0.25 * sin(4 * .pi * n.f * lt)) * e * 0.3
                }
                let fade = t > duration - 0.2 ? max(0, (duration - t) / 0.2) : 1
                left[i] = Float(s * fade)
                right[i] = Float(s * fade)
            }
        }
    }

    private static func swell(t: Double, duration: Double, attack: Double) -> Double {
        let a = min(1, t / attack)
        let fadeStart = duration * 0.62
        let f = t > fadeStart ? max(0, 1 - (t - fadeStart) / (duration - fadeStart)) : 1
        return a * a * (3 - 2 * a) * f
    }
}
