import SwiftUI

// MARK: - Interactive Lesson Player

@MainActor
final class LessonPlayerModel: ObservableObject {
    @Published private(set) var lesson: LearningLesson
    @Published private(set) var stepIndex: Int = 0
    /// Target pitches of the current step already pressed (for chord progress display).
    @Published private(set) var satisfied: Set<Int> = []
    @Published private(set) var heldNotes: Set<Int> = []
    @Published private(set) var isComplete: Bool = false
    @Published private(set) var hitPulse: Int = 0
    @Published private(set) var wrongNote: Int? = nil
    @Published private(set) var isDemoing: Bool = false
    @Published var showStaff: Bool

    weak var bleManager: BLEMIDIManager?
    private var demoTask: Task<Void, Never>? = nil
    private var advanceTask: Task<Void, Never>? = nil
    private var wrongTask: Task<Void, Never>? = nil

    init(lesson: LearningLesson) {
        self.lesson = lesson
        self.showStaff = lesson.showsStaffByDefault
    }

    var steps: [LessonStep] { lesson.steps }
    var currentStep: LessonStep? { stepIndex < steps.count ? steps[stepIndex] : nil }
    var stepCount: Int { steps.count }

    var currentTargets: [LessonTarget] { currentStep?.targets ?? [] }

    var handCues: [HandGuideCue] {
        currentTargets.map(\.cue)
    }

    /// Target keys still waiting to be pressed.
    var remainingTargetNotes: Set<Int> {
        Set(currentTargets.map(\.midi)).subtracting(satisfied)
    }

    var targetHands: [Int: PianoHand] {
        var map: [Int: PianoHand] = [:]
        for t in currentTargets { map[t.midi] = t.hand }
        return map
    }

    // MARK: Lifecycle

    func start(lesson: LearningLesson? = nil) {
        if let lesson { self.lesson = lesson; showStaff = lesson.showsStaffByDefault }
        cancelTasks()
        stepIndex = 0
        satisfied = []
        isComplete = false
        wrongNote = nil
        lightCurrentTargets()
    }

    func stop() {
        cancelTasks()
        PianoAudioEngine.shared.stopAll()
        bleManager?.resetAllKeyLights()
    }

    private func cancelTasks() {
        demoTask?.cancel(); demoTask = nil
        advanceTask?.cancel(); advanceTask = nil
        wrongTask?.cancel(); wrongTask = nil
        isDemoing = false
    }

    /// Screenshot helper: jump to a step.
    func jumpForDemo(to index: Int) {
        stepIndex = max(0, min(index, steps.count - 1))
        satisfied = []
        isComplete = false
    }

    /// Screenshot helper: show the completion overlay.
    func completeForDemo() {
        stepIndex = max(0, steps.count - 1)
        isComplete = true
    }

    func lightCurrentTargets() {
        guard !isComplete, let step = currentStep else {
            bleManager?.updateKeyLights(notes: [])
            return
        }
        bleManager?.updateKeyLights(notes: step.targets.map { (pitch: $0.midi, hand: $0.hand) })
    }

    // MARK: Input

    func noteOn(_ midi: Int) {
        heldNotes.insert(midi)
        guard !isComplete, !isDemoing, let step = currentStep else { return }
        let targetPitches = Set(step.targets.map(\.midi))
        guard targetPitches.contains(midi) else {
            flashWrong(midi)
            return
        }
        if step.isChord {
            // Strict chord check: every key of the chord must be held down together.
            satisfied.insert(midi)
            if targetPitches.isSubset(of: heldNotes) {
                completeStep()
            }
        } else {
            satisfied.insert(midi)
            completeStep()
        }
    }

    func noteOff(_ midi: Int) {
        heldNotes.remove(midi)
        // A chord note released before the whole chord was down no longer counts.
        if let step = currentStep, step.isChord, satisfied.contains(midi),
           !Set(step.targets.map(\.midi)).isSubset(of: satisfied) {
            satisfied.remove(midi)
        }
    }

    private func flashWrong(_ midi: Int) {
        wrongNote = midi
        wrongTask?.cancel()
        wrongTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            self?.wrongNote = nil
        }
    }

    private func completeStep() {
        hitPulse += 1
        // Gentle celebratory chime: replay nothing extra; the played note already sounds.
        advanceTask?.cancel()
        advanceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 380_000_000)
            guard !Task.isCancelled, let self else { return }
            self.advance()
        }
    }

    private func advance() {
        satisfied = []
        if stepIndex + 1 < steps.count {
            stepIndex += 1
            lightCurrentTargets()
        } else {
            isComplete = true
            bleManager?.updateKeyLights(notes: [])
        }
    }

    func skipStep() {
        guard !isComplete else { return }
        advanceTask?.cancel()
        advance()
    }

    func previousStep() {
        guard stepIndex > 0 || isComplete else { return }
        advanceTask?.cancel()
        isComplete = false
        satisfied = []
        if stepIndex > 0 { stepIndex -= 1 }
        lightCurrentTargets()
    }

    // MARK: Demo / Listen

    /// Plays the current step (a chord together) or, for single-note steps, the upcoming phrase (up to 6 steps).
    func playDemo() {
        guard !isComplete, let step = currentStep else { return }
        demoTask?.cancel()
        isDemoing = true
        var phrase: [[LessonTarget]] = []
        if !step.demoPhrase.isEmpty {
            phrase = step.demoPhrase
        } else if step.isChord {
            phrase = [step.targets]
        } else {
            var i = stepIndex
            while i < steps.count && phrase.count < 6 {
                phrase.append(steps[i].targets)
                if steps[i].isChord && i != stepIndex { break }
                i += 1
            }
        }
        demoTask = Task { @MainActor [weak self] in
            for group in phrase {
                guard !Task.isCancelled else { break }
                for t in group { PianoAudioEngine.shared.noteOn(midi: t.midi, velocity: 92) }
                self?.bleManager?.updateKeyLights(notes: group.map { (pitch: $0.midi, hand: $0.hand) })
                try? await Task.sleep(nanoseconds: 480_000_000)
                for t in group { PianoAudioEngine.shared.noteOff(midi: t.midi) }
                try? await Task.sleep(nanoseconds: 70_000_000)
            }
            guard let self, !Task.isCancelled else { return }
            self.isDemoing = false
            self.lightCurrentTargets()
        }
    }
}

// MARK: - Lesson Player View

struct LessonPlayerView: View {
    @ObservedObject var model: LessonPlayerModel
    @ObservedObject var bleManager: BLEMIDIManager
    @ObservedObject var progress: LearningProgressStore
    let songs: [Song]
    let onBackToLessons: () -> Void
    let onOpenLesson: (LearningLesson) -> Void
    let onPlayBridgeSong: (Song, PracticeDifficulty) -> Void

    private let cyan = PianoHand.right.guideColor
    private let amber = PianoHand.left.guideColor
    private let gold = Color(red: 1.0, green: 0.82, blue: 0.22)

    private var unit: LearningUnit? { LearningCurriculum.unit(containing: model.lesson.id) }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 640 || geo.size.width < 760
            let kbHeight = max(96, min(150, geo.size.height * 0.20))
            let horizInset: CGFloat = max(14, min(32, geo.size.width * 0.02))

            ZStack {
                background

                VStack(spacing: 0) {
                    topBar(compact: compact)
                        .padding(.horizontal, compact ? 12 : 22)
                        .padding(.top, compact ? 8 : 14)

                    coachAndStaff(compact: compact, wide: geo.size.width >= 900)
                        .padding(.horizontal, compact ? 12 : 22)
                        .padding(.top, compact ? 6 : 10)

                    Spacer(minLength: 4)

                    HandGuideView(
                        targets: model.isComplete ? [] : model.handCues,
                        pressedNotes: model.heldNotes,
                        compact: compact && geo.size.height < 560,
                        handFilter: .both
                    )
                    .scaleEffect(model.hitPulseScale)
                    .animation(.spring(response: 0.28, dampingFraction: 0.55), value: model.hitPulse)
                    .padding(.bottom, compact ? 6 : 10)

                    PianoKeyboardView(
                        pressedNotes: model.heldNotes.union(bleManager.activePressedNotes),
                        waitingNotes: model.remainingTargetNotes,
                        litLEDNotes: bleManager.litGuideNotes,
                        stageBoost: false,
                        horizontalInset: horizInset,
                        fingerGuides: [:],
                        showFingerGuides: false,
                        targetHands: model.targetHands,
                        onNoteOn: { midi in
                            PianoAudioEngine.shared.noteOn(midi: midi, velocity: 100)
                            model.noteOn(midi)
                        },
                        onNoteOff: { midi in
                            PianoAudioEngine.shared.noteOff(midi: midi)
                            model.noteOff(midi)
                        }
                    )
                    .frame(height: kbHeight)
                }

                if model.isComplete {
                    completionOverlay(compact: compact)
                        .transition(.opacity.combined(with: .scale(scale: 0.94)))
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: model.isComplete)
        }
        .ignoresSafeArea(edges: .bottom)
        .onAppear {
            model.bleManager = bleManager
            PianoAudioEngine.shared.startIfNeeded()
            if !model.isComplete { model.start() }
            progress.markCompletedIfDemo(model: model)
        }
        .onDisappear {
            model.stop()
        }
        .onChange(of: model.isComplete) { _, done in
            if done { progress.markCompleted(model.lesson.id) }
        }
    }

    private var background: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.08, green: 0.05, blue: 0.16), Color(red: 0.03, green: 0.04, blue: 0.10), Color.black],
                startPoint: .top, endPoint: .bottom
            )
            RadialGradient(colors: [(unit?.accent ?? cyan).opacity(0.22), .clear], center: .top, startRadius: 20, endRadius: 700)
        }
        .ignoresSafeArea()
    }

    // MARK: Top Bar

    private func topBar(compact: Bool) -> some View {
        HStack(spacing: compact ? 8 : 12) {
            Button(action: onBackToLessons) {
                Label("Lessons", systemImage: "chevron.left")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .fixedSize()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    if let unit {
                        Text("UNIT \(unit.number)")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .tracking(0.8)
                            .foregroundStyle(.black)
                            .fixedSize()
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(unit.accent, in: Capsule())
                    }
                    Text(model.lesson.title)
                        .font(.system(size: compact ? 14 : 16, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                stepProgress(compact: compact)
            }

            Spacer(minLength: 6)

            Button {
                withAnimation(.easeOut(duration: 0.18)) { model.showStaff.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "music.quarternote.3")
                        .font(.system(size: 11, weight: .bold))
                    if !compact { Text("STAFF").font(.system(size: 10, weight: .black, design: .rounded)) }
                }
                .foregroundStyle(model.showStaff ? .black : .white.opacity(0.8))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(model.showStaff ? Color(red: 0.98, green: 0.94, blue: 0.82) : Color.white.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
            .help("Show or hide the Grand Staff")

            Button { model.playDemo() } label: {
                HStack(spacing: 5) {
                    Image(systemName: model.isDemoing ? "speaker.wave.3.fill" : "play.circle.fill")
                        .font(.system(size: 12, weight: .black))
                    Text(compact ? "DEMO" : "DEMO / LISTEN")
                        .font(.system(size: 11, weight: .black, design: .rounded))
                        .fixedSize()
                }
                .foregroundStyle(.black)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    LinearGradient(colors: [gold, Color(red: 1.0, green: 0.58, blue: 0.16)], startPoint: .top, endPoint: .bottom),
                    in: Capsule()
                )
            }
            .buttonStyle(.plain)
            .help("Hear how this step sounds")
        }
    }

    private func stepProgress(compact: Bool) -> some View {
        let total = max(1, model.stepCount)
        let done = model.isComplete ? total : model.stepIndex
        return HStack(spacing: 8) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14))
                    Capsule()
                        .fill(LinearGradient(colors: [cyan, Color(red: 0.30, green: 0.95, blue: 0.60)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * CGFloat(done) / CGFloat(total))
                }
            }
            .frame(width: compact ? 110 : 200, height: 6)
            Text(model.isComplete ? "Complete" : "Step \(model.stepIndex + 1) of \(total)")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize()
        }
        .animation(.easeOut(duration: 0.25), value: done)
    }

    // MARK: Coach Tip + Staff

    @ViewBuilder
    private func coachAndStaff(compact: Bool, wide: Bool) -> some View {
        if model.showStaff && wide {
            HStack(alignment: .top, spacing: 14) {
                coachCard(compact: compact)
                MiniGrandStaffView(targets: model.currentTargets)
                    .frame(width: 380, height: compact ? 118 : 140)
            }
        } else {
            VStack(spacing: 8) {
                coachCard(compact: compact)
                if model.showStaff {
                    MiniGrandStaffView(targets: model.currentTargets)
                        .frame(height: compact ? 104 : 124)
                        .frame(maxWidth: 460)
                }
            }
        }
    }

    private func coachCard(compact: Bool) -> some View {
        let step = model.currentStep
        return HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(red: 0.30, green: 0.95, blue: 0.60), Color(red: 0.10, green: 0.70, blue: 0.45)], startPoint: .top, endPoint: .bottom))
                Image(systemName: "graduationcap.fill")
                    .font(.system(size: compact ? 16 : 20, weight: .black))
                    .foregroundStyle(.black)
            }
            .frame(width: compact ? 36 : 46, height: compact ? 36 : 46)

            VStack(alignment: .leading, spacing: 5) {
                Text(model.wrongNote != nil ? "NOT QUITE — TRY THE GLOWING KEY!" : "COACH TIP")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(model.wrongNote != nil ? Color(red: 1.0, green: 0.42, blue: 0.36) : Color(red: 0.30, green: 0.95, blue: 0.60))
                Text(step?.tip ?? "Lesson complete!")
                    .font(.system(size: compact ? 13 : 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)

                if let step, step.isChord {
                    HStack(spacing: 6) {
                        ForEach(Array(step.targets.enumerated()), id: \.offset) { _, t in
                            let on = model.satisfied.contains(t.midi) || model.heldNotes.contains(t.midi)
                            Text("\(t.noteName) • \(t.hand.shortTag)\(t.finger)")
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(on ? .black : t.hand.guideColor)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(on ? t.hand.guideColor : t.hand.guideColor.opacity(0.14), in: Capsule())
                                .overlay(Capsule().strokeBorder(t.hand.guideColor.opacity(0.7), lineWidth: 1))
                        }
                        Text("Hold them together")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
            }
            Spacer(minLength: 4)

            VStack(spacing: 6) {
                Button { model.previousStep() } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(model.stepIndex > 0 ? 0.9 : 0.3))
                        .frame(width: 30, height: 26)
                        .background(Color.white.opacity(0.10), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(model.stepIndex == 0)
                .help("Previous step")

                Button { model.skipStep() } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 30, height: 26)
                        .background(Color.white.opacity(0.10), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Skip this step")
            }
        }
        .padding(.horizontal, compact ? 12 : 16)
        .padding(.vertical, compact ? 8 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder((model.wrongNote != nil ? Color(red: 1.0, green: 0.42, blue: 0.36) : Color.white).opacity(0.22), lineWidth: 1.2)
        )
    }

    // MARK: Completion

    private func completionOverlay(compact: Bool) -> some View {
        let next = LearningCurriculum.nextLesson(after: model.lesson.id)
        let bridge = unit?.bridge
        let bridgeSong = bridge.flatMap { b in songs.first { $0.id == b.songId } }

        return ZStack {
            Color.black.opacity(0.72).ignoresSafeArea()
            VStack(spacing: compact ? 10 : 16) {
                Image(systemName: "star.circle.fill")
                    .font(.system(size: compact ? 44 : 60, weight: .black))
                    .foregroundStyle(LinearGradient(colors: [gold, Color(red: 1.0, green: 0.56, blue: 0.14)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: gold.opacity(0.7), radius: 16)
                Text("LESSON COMPLETE!")
                    .font(.system(size: compact ? 26 : 34, weight: .black, design: .rounded))
                    .italic()
                    .tracking(1.5)
                    .foregroundStyle(.white)
                Text("Lesson \(model.lesson.number) • \(model.lesson.title)")
                    .font(.system(size: compact ? 12 : 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)

                HandGuideView(targets: [], compact: true)
                    .scaleEffect(compact ? 0.9 : 1.0)

                VStack(spacing: 10) {
                    if let next {
                        Button { onOpenLesson(next) } label: {
                            completionButtonLabel("Next Lesson →", subtitle: "Lesson \(next.number) • \(next.title)", filled: true, colors: [cyan, Color(red: 0.20, green: 0.60, blue: 1.0)])
                        }
                        .buttonStyle(.plain)
                    }
                    if let bridge, let bridgeSong {
                        Button { onPlayBridgeSong(bridgeSong, bridge.tier) } label: {
                            completionButtonLabel("Play \(bridge.title) →", subtitle: bridge.detail, filled: true, colors: [gold, Color(red: 1.0, green: 0.56, blue: 0.14)])
                        }
                        .buttonStyle(.plain)
                    }
                    HStack(spacing: 10) {
                        Button { model.start() } label: {
                            completionButtonLabel("Replay Lesson", subtitle: nil, filled: false, colors: [])
                        }
                        .buttonStyle(.plain)
                        Button(action: onBackToLessons) {
                            completionButtonLabel("Back to Lessons", subtitle: nil, filled: false, colors: [])
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: 440)
            }
            .padding(compact ? 18 : 30)
            .background(Color(red: 0.07, green: 0.05, blue: 0.16).opacity(0.97), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(gold.opacity(0.55), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.6), radius: 30)
            .padding(16)
        }
    }

    private func completionButtonLabel(_ title: String, subtitle: String?, filled: Bool, colors: [Color]) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 15, weight: .black, design: .rounded))
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .opacity(0.8)
            }
        }
        .foregroundStyle(filled ? .black : .white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(
            filled
                ? AnyShapeStyle(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                : AnyShapeStyle(Color.white.opacity(0.12)),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(filled ? 0.5 : 0.2), lineWidth: 1))
    }
}

private extension LessonPlayerModel {
    var hitPulseScale: CGFloat { 1.0 }
}

extension LearningProgressStore {
    /// Demo hook used by screenshot launch arguments (no-op unless the model was primed for demo completion).
    func markCompletedIfDemo(model: LessonPlayerModel) {}
}

// MARK: - Mini Grand Staff

struct MiniGrandStaffView: View {
    let targets: [LessonTarget]

    var body: some View {
        Canvas { ctx, size in
            draw(ctx: &ctx, size: size)
        }
        .background(Color(red: 0.97, green: 0.95, blue: 0.88), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
    }

    /// Diatonic index: C0 = 0 ... each letter step is one.
    private func diatonic(_ midi: Int) -> Int { FingeringAssigner.diatonicIndex(for: midi) }

    private func draw(ctx: inout GraphicsContext, size: CGSize) {
        let ink = Color(red: 0.10, green: 0.08, blue: 0.12)
        let left: CGFloat = 46
        let right = size.width - 14
        let spacing = max(6, min(9, size.height / 15))
        // Treble staff: top line F5. Bass staff: top line A3.
        let trebleTop = size.height * 0.20
        let bassTop = size.height * 0.62

        for i in 0..<5 {
            let y1 = trebleTop + CGFloat(i) * spacing
            let y2 = bassTop + CGFloat(i) * spacing
            var p = Path()
            p.move(to: CGPoint(x: left - 30, y: y1)); p.addLine(to: CGPoint(x: right, y: y1))
            p.move(to: CGPoint(x: left - 30, y: y2)); p.addLine(to: CGPoint(x: right, y: y2))
            ctx.stroke(p, with: .color(ink.opacity(0.75)), lineWidth: 1)
        }
        // Brace
        var brace = Path()
        brace.move(to: CGPoint(x: left - 30, y: trebleTop))
        brace.addLine(to: CGPoint(x: left - 30, y: bassTop + 4 * spacing))
        ctx.stroke(brace, with: .color(ink), lineWidth: 3)

        let trebleClef = Text("𝄞").font(.system(size: spacing * 5.2)).foregroundStyle(ink)
        ctx.draw(trebleClef, at: CGPoint(x: left - 16, y: trebleTop + spacing * 2.3))
        let bassClef = Text("𝄢").font(.system(size: spacing * 3.4)).foregroundStyle(ink)
        ctx.draw(bassClef, at: CGPoint(x: left - 16, y: bassTop + spacing * 1.4))

        guard !targets.isEmpty else { return }
        let trebleTopDiatonic = diatonic(77) // F5
        let bassTopDiatonic = diatonic(57)  // A3
        let middleC = diatonic(60)

        let count = targets.count
        let xStart = left + 40
        let xEnd = right - 30
        let x = (xStart + xEnd) / 2

        for (i, t) in targets.enumerated() {
            let d = diatonic(t.midi)
            let useTreble = t.hand == .right ? t.midi >= 60 : t.midi >= 60
            _ = useTreble
            let onTreble = t.midi >= 60
            let y: CGFloat
            if onTreble {
                y = trebleTop + CGFloat(trebleTopDiatonic - d) * spacing / 2
            } else {
                y = bassTop + CGFloat(bassTopDiatonic - d) * spacing / 2
            }
            let nx = count == 1 ? x : x + CGFloat(i - count / 2) * 0.0
            // chord notes share the same x
            let noteX = nx

            // Ledger lines
            let staffTop = onTreble ? trebleTop : bassTop
            let staffBottom = staffTop + 4 * spacing
            if y > staffBottom + spacing * 0.4 || y < staffTop - spacing * 0.4 {
                var ly = y > staffBottom ? staffBottom + spacing : staffTop - spacing
                let dir: CGFloat = y > staffBottom ? spacing : -spacing
                while (dir > 0 && ly <= y + 0.5) || (dir < 0 && ly >= y - 0.5) {
                    var lp = Path()
                    lp.move(to: CGPoint(x: noteX - spacing * 1.3, y: ly))
                    lp.addLine(to: CGPoint(x: noteX + spacing * 1.3, y: ly))
                    ctx.stroke(lp, with: .color(ink.opacity(0.8)), lineWidth: 1)
                    ly += dir
                }
            }
            _ = middleC

            let color = t.hand.guideColor
            let w = spacing * 1.35
            let h = spacing * 0.95
            let rect = CGRect(x: noteX - w / 2, y: y - h / 2, width: w, height: h)
            var noteCtx = ctx
            noteCtx.addFilter(.shadow(color: color.opacity(0.9), radius: 5))
            noteCtx.translateBy(x: noteX, y: y)
            noteCtx.rotate(by: .degrees(-18))
            noteCtx.translateBy(x: -noteX, y: -y)
            noteCtx.fill(Path(ellipseIn: rect), with: .color(color))
            ctx.stroke(Path(ellipseIn: rect), with: .color(ink), lineWidth: 1)

            // Stem
            var stem = Path()
            if onTreble {
                stem.move(to: CGPoint(x: noteX + w / 2 - 0.5, y: y))
                stem.addLine(to: CGPoint(x: noteX + w / 2 - 0.5, y: y - spacing * 3.1))
            } else {
                stem.move(to: CGPoint(x: noteX - w / 2 + 0.5, y: y))
                stem.addLine(to: CGPoint(x: noteX - w / 2 + 0.5, y: y + spacing * 3.1))
            }
            ctx.stroke(stem, with: .color(ink), lineWidth: 1.3)

            // Finger number near note
            let fingerText = Text("\(t.finger)")
                .font(.system(size: max(9, spacing * 1.25), weight: .black, design: .rounded))
                .foregroundStyle(color)
            let fy = onTreble ? y - spacing * 4.2 : y + spacing * 4.2
            ctx.draw(fingerText, at: CGPoint(x: noteX, y: min(max(fy, 7), size.height - 7)))
        }

        // Note names under the staff area, right side
        let names = targets.map { "\($0.noteName)" }.joined(separator: "  ")
        let nameText = Text(names)
            .font(.system(size: 11, weight: .black, design: .rounded))
            .foregroundStyle(ink.opacity(0.8))
        ctx.draw(nameText, at: CGPoint(x: right - 40, y: size.height - 9))
    }
}
