import SwiftUI

/// The live part of the screen, top to bottom:
/// - Hero: the round, the current step's name in its own colour, and the time left in that step.
/// - Timeline: every step of every round along x, each column as tall as the step is long (time on y).
///   Columns fill with water as time passes, one drop per second, so past, present and future read at a glance.
/// - Footer: time done and time to go for the whole session, with the playback controls between them.
struct TimerStage: View {
    @Environment(\.uiScale) private var k
    let sequence: TimerSequence
    @ObservedObject var store: TimerStore
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var roundFlash = false

    private var accent: Color { Palette.accent(sequence.color) }
    private var position: TimelinePosition? { store.position }
    private var isBreathing: Bool { sequence.kind == .breathing }
    private var isFinished: Bool { store.status == .finished }
    private var animating: Bool { store.status == .running && !reduceMotion }
    private var inset: CGFloat { compact ? 16 : 32 * k }

    var body: some View {
        VStack(spacing: 0 * k) {
            hero
                .padding(.horizontal, inset)
                .padding(.top, compact ? 16 : 26 * k)
            TimelineChart(segments: segments, elapsed: store.elapsed, finished: isFinished,
                          animating: animating, groupedByRound: !isBreathing && sequence.rounds > 1,
                          currentRound: position?.round, compact: compact, color: color(for:))
                .padding(.horizontal, inset)
                .padding(.top, compact ? 12 : 22 * k)
                .frame(maxHeight: .infinity)
            footer
                .padding(.horizontal, inset)
                .padding(.vertical, compact ? 14 : 20 * k)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            // The whole stage takes on the current step's colour, so a glance across the room says which step it is.
            ZStack {
                RoundedRectangle(cornerRadius: 22 * k).fill(Palette.panel)
                RoundedRectangle(cornerRadius: 22 * k)
                    .fill(LinearGradient(colors: [currentColor.opacity(store.isActive ? 0.24 : 0.10), .clear],
                                         startPoint: .topLeading, endPoint: .bottom))
            }
        }
        .overlay { RoundedRectangle(cornerRadius: 22 * k).strokeBorder(currentColor.opacity(0.22)) }
        .motion(.easeInOut(duration: 0.6), value: currentStepKey)
        .motion(.easeInOut(duration: 0.6), value: store.status)
    }

    // MARK: Hero

    private var hero: some View {
        let layout = compact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 24 * k))
        return layout {
            VStack(alignment: .leading, spacing: compact ? 8 : 12 * k) {
                roundBadge
                ZStack(alignment: .leading) {
                    Text(heroTitle)
                        .font(Typeface.ui(compact ? 36 : 64 * k, .bold))
                        .foregroundStyle(currentColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .id(heroTitle)
                        .transition(.asymmetric(insertion: .push(from: .bottom), removal: .push(from: .bottom)))
                }
                .clipped()
                .motion(.spring(response: 0.45, dampingFraction: 0.85), value: heroTitle)
                .accessibilityAddTraits(.updatesFrequently)
            }
            if !compact { Spacer(minLength: 0) }
            Group {
                if isFinished {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: compact ? 60 : 72 * k, weight: .light))
                        .foregroundStyle(accent)
                        .symbolEffect(.bounce, value: isFinished)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    Text(clockString(stepRemaining))
                        .font(Typeface.number(compact ? 76 : (stepRemaining >= 3600 ? 76 : 100)))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(compact ? 0.5 : 1)
                        .contentTransition(.numericText(countsDown: true))
                        .motion(.easeOut(duration: 0.2), value: stepRemaining)
                        .accessibilityLabel("\(durationLabel(stepRemaining)) left in \(heroTitle)")
                }
            }
            .frame(maxWidth: compact ? .infinity : nil)
        }
        .motion(.spring(response: 0.5, dampingFraction: 0.75), value: isFinished)
    }

    /// The round is the first thing you read: a bold pill that flashes when a new round starts.
    private var roundBadge: some View {
        HStack(spacing: 8 * k) {
            Image(systemName: isBreathing ? "wind" : "repeat")
                .font(.system(size: 13 * k, weight: .bold))
            Text(roundText)
                .font(Typeface.ui(15 * k, .bold))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .textCase(.uppercase)
        .foregroundStyle(roundFlash ? Palette.onAccent(sequence.color) : accent)
        .padding(.horizontal, 13 * k)
        .padding(.vertical, 7 * k)
        .background(roundFlash ? accent : accent.opacity(0.16), in: Capsule())
        .scaleEffect(roundFlash && !reduceMotion ? 1.08 : 1, anchor: .leading)
        .motion(.spring(response: 0.35, dampingFraction: 0.6), value: roundFlash)
        .motion(.snappy, value: roundText)
        .onChange(of: position?.round) { old, new in
            guard !isBreathing, let old, let new, new > old else { return }
            roundFlash = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { roundFlash = false }
        }
    }

    private var roundText: String {
        if isBreathing {
            let total = sequence.breathCount
            if isFinished { return "\(total) breaths done" }
            return "Breath \((position?.round ?? 0) + 1) of \(total)"
        }
        if sequence.rounds > 1 {
            if isFinished { return "All \(sequence.rounds) rounds done" }
            return "Round \((position?.round ?? 0) + 1) of \(sequence.rounds)"
        }
        if isFinished { return "Done" }
        return "Step \((position?.step ?? 0) + 1) of \(sequence.steps.count)"
    }

    private var heroTitle: String {
        if isFinished { return "Complete" }
        guard let position else { return sequence.name }
        return sequence.label(for: position)
    }

    private var stepRemaining: Int {
        guard let position else { return 0 }
        return Int(ceil(position.endsAt - store.elapsed))
    }

    // MARK: Footer

    /// Whole-session time, labelled in words so it cannot be mistaken for the step timer.
    @ViewBuilder
    private var footer: some View {
        let total = Double(sequence.totalSeconds)
        let done = Int(min(total, store.elapsed))
        let left = max(0, Int(ceil(total - store.elapsed)))
        if compact {
            VStack(spacing: 14) {
                controls
                HStack {
                    sessionLabel("Done", value: done, alignment: .leading)
                    Spacer()
                    sessionLabel("To go", value: left, alignment: .trailing)
                }
            }
        } else {
            HStack {
                sessionLabel("Done", value: done, alignment: .leading)
                Spacer(minLength: 12)
                controls
                Spacer(minLength: 12)
                sessionLabel("To go", value: left, alignment: .trailing)
            }
        }
    }

    private func sessionLabel(_ title: String, value: Int, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 3 * k) {
            Text(title)
                .font(Typeface.ui(11 * k, .semibold))
                .textCase(.uppercase)
                .foregroundStyle(Palette.secondary)
            Text(clockString(value))
                .font(Typeface.ui(20 * k, .medium))
                .monospacedDigit()
        }
        .frame(width: compact ? nil : 130 * k, alignment: alignment == .leading ? .leading : .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(durationLabel(value)) \(title.lowercased()) in session")
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 12 * k) {
            control("Reset timer", symbol: "arrow.counterclockwise", enabled: store.status != .ready) { store.reset() }
            Button { store.toggle() } label: {
                HStack(spacing: 8 * k) {
                    Image(systemName: store.status == .running ? "pause.fill" : "play.fill")
                        .contentTransition(.symbolEffect(.replace))
                    Text(primaryTitle)
                        .contentTransition(.interpolate)
                }
                .font(Typeface.ui(15 * k, .semibold))
                .foregroundStyle(Palette.onAccent(sequence.color))
                .frame(width: compact ? 132 : 158 * k, height: 45 * k)
                .background(accent, in: Capsule())
                .shadow(color: accent.opacity(store.status == .running ? 0 : 0.35), radius: 14, y: 4)
            }
            .buttonStyle(HoverButtonStyle(cornerRadius: 25 * k))
            .motion(.snappy(duration: 0.28), value: store.status)
            control(isBreathing ? "Skip breath phase" : "Next step", symbol: "forward.end.fill", enabled: store.isActive) {
                store.skip()
            }
        }
    }

    private func control(_ label: String, symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13 * k, weight: .medium))
                .frame(width: compact ? 44 : 39 * k, height: compact ? 44 : 39 * k)
                .background(Palette.raised, in: Circle())
                .overlay { Circle().strokeBorder(Palette.line) }
        }
        .buttonStyle(HoverButtonStyle(cornerRadius: 20 * k))
        .disabled(!enabled)
        .help(label)
        .accessibilityLabel(label)
    }

    private var primaryTitle: String {
        switch store.status {
        case .ready: "Start"
        case .running: "Pause"
        case .paused: "Resume"
        case .finished: "Start again"
        }
    }

    // MARK: Colour and segments

    /// The first step uses the sequence colour; each other step gets its own, so Wall sit and Rest never look alike.
    private func color(for stepIndex: Int) -> Color {
        Palette.stepColor(sequence.color, step: stepIndex)
    }

    private var currentColor: Color {
        if isFinished { return accent }
        return color(for: position?.step ?? 0)
    }

    private var currentStepKey: String {
        "\(position?.step ?? -1)-\(isFinished)"
    }

    /// Breathing sessions are drawn a minute per column; the breath itself is in the hero.
    private var segments: [TimelineSegment] {
        var result: [TimelineSegment] = []
        switch sequence.kind {
        case .intervals:
            var start = 0.0
            for round in 0..<sequence.rounds {
                for (index, step) in sequence.steps.enumerated() {
                    let end = start + Double(step.seconds)
                    result.append(.init(id: result.count, name: step.name, step: index, round: round, start: start, end: end))
                    start = end
                }
            }
        case .breathing:
            for minute in 0..<sequence.breathingMinutes {
                result.append(.init(id: minute, name: "\(minute + 1)", step: 0, round: 0,
                                    start: Double(minute * 60), end: Double((minute + 1) * 60)))
            }
        }
        return result
    }
}

struct TimelineSegment: Identifiable {
    let id: Int
    let name: String
    let step: Int
    let round: Int
    let start: Double
    let end: Double
    var length: Double { end - start }
}

// MARK: - Timeline chart

private struct TimelineChart: View {
    @Environment(\.uiScale) private var k
    let segments: [TimelineSegment]
    let elapsed: Double
    let finished: Bool
    let animating: Bool
    let groupedByRound: Bool
    let currentRound: Int?
    let compact: Bool
    let color: (Int) -> Color

    var body: some View {
        GeometryReader { proxy in
            let rounds = groupedByRound ? (segments.map(\.round).max() ?? 0) + 1 : 1
            let columnCount = CGFloat(max(1, segments.count))
            let columnGap = compact ? min(6, proxy.size.width / columnCount * 0.2) : 6
            let roundGap = compact ? min(20, proxy.size.width / CGFloat(rounds) * 0.15) : 20
            let gaps = CGFloat(max(0, segments.count - rounds)) * columnGap + CGFloat(rounds - 1) * roundGap
            let width = max(compact ? 0 : 3, (proxy.size.width - gaps) / columnCount)
            let showRoundLabel = groupedByRound && (!compact || proxy.size.width / CGFloat(rounds) >= 18)
            let labelHeight: CGFloat = width >= 34 ? (showRoundLabel ? 52 : 34) : (showRoundLabel ? 24 : 0)
            let chartHeight = max(60, proxy.size.height - labelHeight - 14)
            let longest = segments.map(\.length).max() ?? 1

            HStack(alignment: .bottom, spacing: roundGap) {
                ForEach(0..<rounds, id: \.self) { round in
                    let columns = groupedByRound ? segments.filter { $0.round == round } : segments
                    VStack(spacing: 6 * k) {
                        HStack(alignment: .bottom, spacing: columnGap) {
                            ForEach(columns) { segment in
                                column(segment, width: width,
                                       height: chartHeight * max(0.2, segment.length / longest),
                                       showLabel: width >= 34)
                            }
                        }
                        if showRoundLabel {
                            Text(width >= 22 ? "Round \(round + 1)" : "\(round + 1)")
                                .font(Typeface.ui(11 * k, round == currentRound ? .bold : .medium))
                                .foregroundStyle(round == currentRound ? Palette.ink : Palette.secondary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 3 * k)
                                .background(round == currentRound ? Palette.ink.opacity(0.08) : .clear, in: Capsule())
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }

    private func column(_ segment: TimelineSegment, width: CGFloat, height: CGFloat, showLabel: Bool) -> some View {
        let tint = color(segment.step)
        let level = finished ? 1 : max(0, min(1, (elapsed - segment.start) / segment.length))
        let isCurrent = !finished && elapsed >= segment.start && elapsed < segment.end
        let isPast = finished || elapsed >= segment.end
        let shape = RoundedRectangle(cornerRadius: min(10, width / 3))

        return VStack(spacing: 5 * k) {
            ZStack(alignment: .bottom) {
                // Future time: an empty glass with a dashed rim.
                shape.fill(tint.opacity(isCurrent ? 0.12 : 0.06))
                LiquidShape(level: level, phase: animating && isCurrent ? elapsed * 3 : 0,
                            amplitude: animating && isCurrent ? 3.5 : 0)
                    .fill(LinearGradient(colors: [tint, tint.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                    .opacity(isPast && !finished ? 0.5 : 1)
                if isCurrent && animating {
                    Drop(elapsed: elapsed - segment.start, level: level, tint: tint)
                }
                if isPast && width >= 22 {
                    Image(systemName: "checkmark")
                        .font(.system(size: min(14, width / 3), weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.bottom, 8 * k)
                }
            }
            .frame(width: width, height: height)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(tint.opacity(isCurrent ? 0.9 : (isPast ? 0.25 : 0.35)),
                                   style: StrokeStyle(lineWidth: isCurrent ? 2 : 1, dash: isPast || isCurrent ? [] : [4, 4]))
            }
            .shadow(color: isCurrent ? tint.opacity(0.45) : .clear, radius: 14)
            .scaleEffect(isCurrent ? 1.0 : 0.97, anchor: .bottom)

            if showLabel {
                Text(segment.name)
                    .font(Typeface.ui(11 * k, isCurrent ? .bold : .medium))
                    .foregroundStyle(isCurrent ? tint : Palette.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: width, height: 22 * k)
            }
        }
    }
}

/// Water in a column. The surface ripples while the timer runs.
private struct LiquidShape: Shape {
    var level: Double
    var phase: Double
    var amplitude: Double

    func path(in rect: CGRect) -> Path {
        guard level > 0 else { return Path() }
        let surface = rect.maxY - rect.height * level
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        var x = rect.minX
        while x <= rect.maxX {
            let wave = sin(phase + Double((x - rect.minX) / max(1, rect.width)) * 2 * .pi) * amplitude
            path.addLine(to: CGPoint(x: x, y: max(rect.minY, surface + wave)))
            x += 2
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: max(rect.minY, surface)))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// One drop falls into the current column every second, landing on the water's surface.
private struct Drop: View {
    @Environment(\.uiScale) private var k
    let elapsed: Double
    let level: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let t = elapsed - floor(elapsed)
            let surface = proxy.size.height * (1 - level)
            let y = (surface - 8) * t * t
            Capsule()
                .fill(tint)
                .frame(width: 6 * k, height: 9 * k)
                .position(x: proxy.size.width / 2, y: max(4, y))
                .opacity(t < 0.92 ? 1 : 0)
        }
    }
}
