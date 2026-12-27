import SwiftUI

// MARK: - Learning Mode Curriculum Browser

struct LearningModeView: View {
    @ObservedObject var progress: LearningProgressStore
    @ObservedObject var bleManager: BLEMIDIManager
    let onOpenLesson: (LearningLesson) -> Void
    let onBack: () -> Void

    @State private var selectedUnitId: String = LearningCurriculum.units.first?.id ?? "unit-1"

    private let gold = Color(red: 1.0, green: 0.82, blue: 0.22)
    private let cyan = Color(red: 0.25, green: 0.90, blue: 1.0)
    private let emerald = Color(red: 0.18, green: 0.92, blue: 0.42)

    private var selectedUnit: LearningUnit {
        LearningCurriculum.units.first { $0.id == selectedUnitId } ?? LearningCurriculum.units[0]
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 580 || geo.size.width < 840
            let narrow = geo.size.width < 720
            ZStack {
                background
                VStack(spacing: 0) {
                    header(compact: compact)
                    progressStrip(compact: compact)
                    if narrow {
                        VStack(spacing: 10) {
                            unitRow(compact: true)
                            lessonList(compact: true)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    } else {
                        HStack(alignment: .top, spacing: compact ? 10 : 18) {
                            unitColumn(compact: compact)
                                .frame(width: max(230, min(320, geo.size.width * 0.30)))
                            lessonList(compact: compact)
                                .frame(maxWidth: .infinity)
                        }
                        .padding(.horizontal, compact ? 12 : 22)
                        .padding(.vertical, compact ? 10 : 16)
                    }
                }
            }
        }
        .onAppear {
            if let next = progress.nextLessonToPlay, let unit = LearningCurriculum.unit(containing: next.id) {
                selectedUnitId = unit.id
            }
        }
    }

    private var background: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.10, green: 0.04, blue: 0.18), Color(red: 0.04, green: 0.05, blue: 0.12), Color(red: 0.01, green: 0.02, blue: 0.05)],
                startPoint: .top, endPoint: .bottom
            )
            RadialGradient(colors: [Color(red: 0.18, green: 0.92, blue: 0.42).opacity(0.22), .clear], center: .topLeading, startRadius: 10, endRadius: 760)
            RadialGradient(colors: [cyan.opacity(0.16), .clear], center: .bottomTrailing, startRadius: 10, endRadius: 700)
        }
        .ignoresSafeArea()
    }

    private func header(compact: Bool) -> some View {
        HStack(spacing: 14) {
            Button(action: onBack) {
                Label("Songs", systemImage: "chevron.left")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .fixedSize()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                Text("LEARNING MODE")
                    .font(.system(size: compact ? 24 : 38, weight: .black))
                    .italic()
                    .tracking(1.5)
                    .foregroundStyle(LinearGradient(colors: [.white, Color(red: 0.75, green: 1.0, blue: 0.85), .white], startPoint: .top, endPoint: .bottom))
                    .shadow(color: emerald.opacity(0.6), radius: 10)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if !compact {
                    Text("Step-by-step lessons from your first notes to real songs")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            Spacer(minLength: 8)

            if let next = progress.nextLessonToPlay {
                Button { onOpenLesson(next) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill").font(.system(size: 11, weight: .black))
                        Text(progress.completedCount == 0 ? "START LESSON 1" : (progress.completedCount >= progress.totalCount ? "REPLAY LESSONS" : "CONTINUE"))
                            .font(.system(size: compact ? 10 : 12, weight: .black, design: .rounded))
                            .fixedSize()
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, compact ? 10 : 14)
                    .padding(.vertical, compact ? 7 : 9)
                    .background(LinearGradient(colors: [emerald, Color(red: 0.10, green: 0.75, blue: 0.55)], startPoint: .top, endPoint: .bottom), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                    .shadow(color: emerald.opacity(0.55), radius: 10)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, compact ? 16 : 26)
        .padding(.top, compact ? 8 : 18)
        .padding(.bottom, compact ? 6 : 10)
    }

    private func progressStrip(compact: Bool) -> some View {
        let done = progress.completedCount
        let total = max(1, progress.totalCount)
        return HStack(spacing: 12) {
            Image(systemName: "graduationcap.fill")
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(emerald)
            Text("\(done) / \(total) LESSONS COMPLETE")
                .font(.system(size: 11, weight: .black, design: .rounded))
                .tracking(1.0)
                .foregroundStyle(.white)
                .fixedSize()
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule()
                        .fill(LinearGradient(colors: [emerald, cyan], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * CGFloat(done) / CGFloat(total))
                }
            }
            .frame(height: 7)
            HStack(spacing: 5) {
                Circle().fill(PianoHand.left.guideColor).frame(width: 8, height: 8)
                Text("Left").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(PianoHand.left.guideColor)
                Circle().fill(PianoHand.right.guideColor).frame(width: 8, height: 8)
                Text("Right").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(PianoHand.right.guideColor)
            }
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        .padding(.horizontal, compact ? 12 : 22)
    }

    // MARK: Units

    private func unitColumn(compact: Bool) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: compact ? 8 : 10) {
                ForEach(LearningCurriculum.units) { unit in
                    unitCard(unit, compact: compact)
                }
            }
        }
    }

    private func unitRow(compact: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LearningCurriculum.units) { unit in
                    unitCard(unit, compact: true)
                        .frame(width: 220)
                }
            }
        }
    }

    private func unitCard(_ unit: LearningUnit, compact: Bool) -> some View {
        let selected = unit.id == selectedUnitId
        let unlocked = progress.isUnitUnlocked(unit)
        let done = unit.lessons.filter { progress.isCompleted($0.id) }.count
        return Button {
            withAnimation(.easeOut(duration: 0.16)) { selectedUnitId = unit.id }
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(unit.accent.opacity(selected ? 0.95 : 0.25))
                    if unlocked {
                        Text("\(unit.number)")
                            .font(.system(size: 18, weight: .black, design: .rounded))
                            .foregroundStyle(selected ? .black : unit.accent)
                    } else {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 14, weight: .black))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 3) {
                    Text("UNIT \(unit.number)")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(unit.accent)
                    Text(unit.title)
                        .font(.system(size: compact ? 12 : 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text("\(done)/\(unit.lessons.count) lessons • Song: \(unit.bridge.title)")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(selected ? Color.white.opacity(0.12) : Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? unit.accent.opacity(0.9) : Color.white.opacity(0.10), lineWidth: selected ? 1.6 : 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: Lessons

    private func lessonList(compact: Bool) -> some View {
        let unit = selectedUnit
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: compact ? 8 : 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("UNIT \(unit.number) • \(unit.title.uppercased())")
                        .font(.system(size: compact ? 14 : 18, weight: .black, design: .rounded))
                        .foregroundStyle(unit.accent)
                    Text(unit.subtitle)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .padding(.bottom, 2)

                ForEach(unit.lessons) { lesson in
                    lessonRow(lesson, unit: unit, compact: compact)
                }

                bridgeCard(unit, compact: compact)
            }
            .padding(.bottom, 12)
        }
    }

    private func lessonRow(_ lesson: LearningLesson, unit: LearningUnit, compact: Bool) -> some View {
        let unlocked = progress.isUnlocked(lesson)
        let completed = progress.isCompleted(lesson.id)
        let isNext = progress.nextLessonToPlay?.id == lesson.id && !completed
        return Button {
            if unlocked { onOpenLesson(lesson) }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(completed ? emerald : (unlocked ? unit.accent.opacity(0.9) : Color.white.opacity(0.10)))
                    if completed {
                        Image(systemName: "checkmark")
                            .font(.system(size: 16, weight: .black))
                            .foregroundStyle(.black)
                    } else if unlocked {
                        Text("\(lesson.number)")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(.black)
                    } else {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 13, weight: .black))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("LESSON \(lesson.number)")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .tracking(1.0)
                            .foregroundStyle(unit.accent)
                        if isNext {
                            Text("UP NEXT")
                                .font(.system(size: 8, weight: .black, design: .rounded))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(gold, in: Capsule())
                        }
                    }
                    Text(lesson.title)
                        .font(.system(size: compact ? 14 : 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(unlocked ? .white : .white.opacity(0.5))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(lesson.summary)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(unlocked ? 0.68 : 0.4))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 6)

                HStack(spacing: 8) {
                    Image(systemName: lesson.icon)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(unit.accent.opacity(unlocked ? 0.9 : 0.35))
                    Text("\(lesson.steps.count) steps")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(.white.opacity(unlocked ? 0.7 : 0.2))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, compact ? 9 : 12)
            .background(Color.black.opacity(0.40), in: RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(isNext ? gold.opacity(0.8) : Color.white.opacity(0.10), lineWidth: isNext ? 1.6 : 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!unlocked)
    }

    private func bridgeCard(_ unit: LearningUnit, compact: Bool) -> some View {
        let unitDone = unit.lessons.allSatisfy { progress.isCompleted($0.id) }
        return HStack(spacing: 12) {
            Image(systemName: "music.note.house.fill")
                .font(.system(size: 20, weight: .black))
                .foregroundStyle(gold)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text("CONTINUE TO SONG")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(gold)
                Text(unit.bridge.title)
                    .font(.system(size: compact ? 14 : 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(unitDone ? "Finish any lesson in this unit and tap “Play \(unit.bridge.title)” • \(unit.bridge.detail)" : "Unlocked when you finish this unit's lessons • \(unit.bridge.detail)")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            if unitDone {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 18, weight: .black))
                    .foregroundStyle(emerald)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, compact ? 9 : 12)
        .background(
            LinearGradient(colors: [gold.opacity(0.16), Color.black.opacity(0.35)], startPoint: .leading, endPoint: .trailing),
            in: RoundedRectangle(cornerRadius: 16)
        )
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(gold.opacity(0.45), style: StrokeStyle(lineWidth: 1.2, dash: [6, 4])))
    }
}
