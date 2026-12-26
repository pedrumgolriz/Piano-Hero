import Foundation
import AVFoundation

/// Low-latency polyphonic piano audio engine + synthesized woodblock/metronome click.
/// Uses Apple's built-in General MIDI DLS SoundBank on macOS when available,
/// and falls back seamlessly to a warm polyphonic synthesized piano (AVAudioSourceNode)
/// that works identically on iOS, iOS Simulator, and macOS with zero external files.
final class PianoAudioEngine: @unchecked Sendable {
    static let shared = PianoAudioEngine()

    private let engine = AVAudioEngine()
    private let sampler = AVAudioUnitSampler()
    private var synthNode: AVAudioSourceNode?
    private var clickNode: AVAudioSourceNode?
    private var usingSampler = false
    private var isStarted = false

    private let voiceLock = NSLock()
    private var voices: [SynthVoice] = []
    private let clickLock = NSLock()
    private var clickVoices: [ClickVoice] = []
    private let sampleRate: Double = 44100.0

    var isMuted: Bool = false
    var guideVolume: Float = 0.42

    private struct SynthVoice {
        let midi: Int
        let frequency: Double
        var phase: Double = 0
        var velocity: Double
        var age: Double = 0
        var released: Bool = false
        var releaseAge: Double = 0
    }

    private struct ClickVoice {
        let frequency: Double
        let amplitude: Double
        let decayRate: Double
        var phase: Double = 0
        var age: Double = 0
    }

    private init() {
        setupAudioSession()
        setupEngine()
    }

    private func setupAudioSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setPreferredIOBufferDuration(0.005)
        try? session.setActive(true)
        #endif
    }

    private func setupEngine() {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!

        #if os(macOS)
        let dlsPath = "/System/Library/Components/CoreAudio.component/Contents/Resources/gs_instruments.dls"
        if FileManager.default.fileExists(atPath: dlsPath) {
            engine.attach(sampler)
            engine.connect(sampler, to: engine.mainMixerNode, format: format)
            let url = URL(fileURLWithPath: dlsPath)
            do {
                try sampler.loadSoundBankInstrument(
                    at: url,
                    program: 0, // Acoustic Grand Piano
                    bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB),
                    bankLSB: UInt8(kAUSampler_DefaultBankLSB)
                )
                usingSampler = true
            } catch {
                usingSampler = false
            }
        }
        #endif

        if !usingSampler {
            let sr = sampleRate
            let node = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
                guard let self else { return noErr }
                let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
                guard abl.count >= 2,
                      let left = abl[0].mData?.assumingMemoryBound(to: Float.self),
                      let right = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                    return noErr
                }

                self.voiceLock.lock()
                var localVoices = self.voices
                self.voiceLock.unlock()

                let dt = 1.0 / sr
                let frames = Int(frameCount)

                if localVoices.isEmpty {
                    for i in 0..<frames {
                        left[i] = 0
                        right[i] = 0
                    }
                    return noErr
                }

                for i in 0..<frames {
                    var sample = 0.0
                    for idx in 0..<localVoices.count {
                        let v = localVoices[idx]
                        let attack = min(1.0, v.age / 0.008)
                        let decay = exp(-v.age * (1.5 + (Double(v.midi) - 36.0) * 0.025))
                        let releaseEnv = v.released ? exp(-v.releaseAge * 14.0) : 1.0
                        let env = attack * decay * releaseEnv * v.velocity * 0.22

                        let p = v.phase
                        let hammer = exp(-v.age * 18.0) * 0.25
                        let tone = sin(p)
                            + 0.42 * sin(2.0 * p)
                            + 0.18 * sin(3.0 * p)
                            + hammer * sin(4.0 * p)
                        sample += tone * env

                        localVoices[idx].phase += 2.0 * .pi * v.frequency * dt
                        if localVoices[idx].phase > 2.0 * .pi {
                            localVoices[idx].phase -= 2.0 * .pi
                        }
                        localVoices[idx].age += dt
                        if localVoices[idx].released {
                            localVoices[idx].releaseAge += dt
                        }
                    }
                    let clipped = Float(tanh(sample))
                    left[i] = clipped
                    right[i] = clipped
                }

                localVoices.removeAll { v in
                    (v.released && v.releaseAge > 0.35) || v.age > 4.5
                }

                self.voiceLock.lock()
                self.voices = localVoices
                self.voiceLock.unlock()
                return noErr
            }
            self.synthNode = node
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
        }

        // Dedicated woodblock / metronome click node (runs identically on macOS and iOS)
        let clickSr = sampleRate
        let cNode = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard abl.count >= 2,
                  let left = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                return noErr
            }

            self.clickLock.lock()
            var localClicks = self.clickVoices
            self.clickLock.unlock()

            let dt = 1.0 / clickSr
            let frames = Int(frameCount)

            if localClicks.isEmpty {
                for i in 0..<frames {
                    left[i] = 0
                    right[i] = 0
                }
                return noErr
            }

            for i in 0..<frames {
                var sample = 0.0
                for idx in 0..<localClicks.count {
                    let c = localClicks[idx]
                    let attack = min(1.0, c.age / 0.0012)
                    let env = attack * exp(-c.age * c.decayRate) * c.amplitude
                    // Crisp woodblock: resonant fundamental + 2.1x wooden overtone + brief transient
                    let transient = exp(-c.age * 320.0) * 0.35
                    let tone = sin(c.phase) + 0.38 * sin(c.phase * 2.12) + transient * sin(c.phase * 3.4)
                    sample += tone * env

                    localClicks[idx].phase += 2.0 * .pi * c.frequency * dt
                    if localClicks[idx].phase > 2.0 * .pi {
                        localClicks[idx].phase -= 2.0 * .pi
                    }
                    localClicks[idx].age += dt
                }
                let out = Float(tanh(sample))
                left[i] = out
                right[i] = out
            }

            localClicks.removeAll { $0.age > 0.065 }

            self.clickLock.lock()
            self.clickVoices = localClicks
            self.clickLock.unlock()
            return noErr
        }
        self.clickNode = cNode
        engine.attach(cNode)
        engine.connect(cNode, to: engine.mainMixerNode, format: format)

        engine.mainMixerNode.outputVolume = 0.85
    }

    func startIfNeeded() {
        guard !isStarted else { return }
        do {
            try engine.start()
            isStarted = true
        } catch {
            isStarted = false
        }
    }

    /// Plays a crisp synthesized woodblock click (accented higher pitch on beat 1, softer on beats 2-4).
    func playMetronomeClick(accent: Bool) {
        guard !isMuted else { return }
        startIfNeeded()
        let click = ClickVoice(
            frequency: accent ? 1320.0 : 880.0,
            amplitude: accent ? 0.42 : 0.27,
            decayRate: accent ? 88.0 : 108.0
        )
        clickLock.lock()
        if clickVoices.count > 6 {
            clickVoices.removeFirst(clickVoices.count - 6)
        }
        clickVoices.append(click)
        clickLock.unlock()
    }

    func noteOn(midi: Int, velocity: Int = 96, isGuide: Bool = false) {
        guard !isMuted else { return }
        startIfNeeded()
        let clampedMidi = max(21, min(108, midi))
        let scaledVel = isGuide ? Int(Float(velocity) * guideVolume) : velocity
        let finalVel = max(1, min(127, scaledVel))

        if usingSampler {
            sampler.startNote(UInt8(clampedMidi), withVelocity: UInt8(finalVel), onChannel: 0)
        } else {
            let freq = 440.0 * pow(2.0, Double(clampedMidi - 69) / 12.0)
            let voice = SynthVoice(
                midi: clampedMidi,
                frequency: freq,
                phase: 0,
                velocity: Double(finalVel) / 127.0
            )
            voiceLock.lock()
            if voices.count > 24 {
                voices.removeFirst(voices.count - 24)
            }
            voices.append(voice)
            voiceLock.unlock()
        }
    }

    func noteOff(midi: Int) {
        let clampedMidi = max(21, min(108, midi))
        if usingSampler {
            sampler.stopNote(UInt8(clampedMidi), onChannel: 0)
        } else {
            voiceLock.lock()
            for i in voices.indices where voices[i].midi == clampedMidi && !voices[i].released {
                voices[i].released = true
                voices[i].releaseAge = 0
            }
            voiceLock.unlock()
        }
    }

    func stopAll() {
        if usingSampler {
            for m in UInt8(21)...UInt8(108) {
                sampler.stopNote(m, onChannel: 0)
            }
        } else {
            voiceLock.lock()
            voices.removeAll()
            voiceLock.unlock()
        }
    }
}
