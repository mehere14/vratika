import Foundation

struct TimerStep: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var seconds: Int
}

enum SequenceKind: String, Codable, CaseIterable, Identifiable {
    case intervals, breathing

    var id: Self { self }
    var title: String { self == .intervals ? "Intervals" : "Breathing" }
}

struct TimerSequence: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var symbol: String
    var color: String
    var kind: SequenceKind = .intervals
    var steps: [TimerStep]
    var rounds: Int = 1
    var breathingMinutes: Int = 15
    /// Default 4 s in, 8 s humming out: five breaths a minute.
    var inhaleSeconds: Int = 4
    var exhaleSeconds: Int = 8

    var totalSeconds: Int {
        switch kind {
        case .intervals: steps.reduce(0) { $0 + $1.seconds } * rounds
        case .breathing: breathingMinutes * 60
        }
    }

    static let breathPhaseRange = 2...20

    var cycleSeconds: Double { Double(inhaleSeconds + exhaleSeconds) }
    var breathCount: Int { Int(ceil(Double(totalSeconds) / cycleSeconds)) }
    var breathsPerMinute: Double { 60 / cycleSeconds }

    static func blank() -> Self {
        .init(name: "", symbol: "timer", color: "peach", steps: [.init(name: "", seconds: 60)])
    }

    static let examples: [Self] = [
        .init(id: UUID(uuidString: "7B6BF01B-442F-462A-AF58-C4A012848001")!, name: "Isometric workout", symbol: "figure.strengthtraining.traditional", color: "peach",
              steps: [.init(name: "Wall sit", seconds: 120), .init(name: "Rest", seconds: 60)], rounds: 4),
        .init(id: UUID(uuidString: "7B6BF01B-442F-462A-AF58-C4A012848002")!, name: "Humming breathing", symbol: "wind", color: "mint", kind: .breathing, steps: []),
        .init(id: UUID(uuidString: "7B6BF01B-442F-462A-AF58-C4A012848003")!, name: "Pomodoro", symbol: "book", color: "lavender",
              steps: [.init(name: "Focus", seconds: 1500), .init(name: "Break", seconds: 300)], rounds: 4)
    ]
}

extension TimerStep {
    enum CodingKeys: String, CodingKey { case id, name, seconds }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
                  name: try values.decode(String.self, forKey: .name),
                  seconds: try values.decode(Int.self, forKey: .seconds))
    }
}

extension TimerSequence {
    enum CodingKeys: String, CodingKey {
        case id, name, symbol, color, kind, steps, rounds, breathingMinutes, inhaleSeconds, exhaleSeconds
        case breathsPerMinute // Older saves stored a rate instead of inhale and exhale lengths.
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(name, forKey: .name)
        try values.encode(symbol, forKey: .symbol)
        try values.encode(color, forKey: .color)
        try values.encode(kind, forKey: .kind)
        try values.encode(steps, forKey: .steps)
        try values.encode(rounds, forKey: .rounds)
        try values.encode(breathingMinutes, forKey: .breathingMinutes)
        try values.encode(inhaleSeconds, forKey: .inhaleSeconds)
        try values.encode(exhaleSeconds, forKey: .exhaleSeconds)
    }

    /// Fields added after the first release fall back to their defaults, so older saves still load.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
            name: try values.decode(String.self, forKey: .name),
            symbol: try values.decodeIfPresent(String.self, forKey: .symbol) ?? "timer",
            color: try values.decodeIfPresent(String.self, forKey: .color) ?? "peach",
            kind: try values.decodeIfPresent(SequenceKind.self, forKey: .kind) ?? .intervals,
            steps: try values.decodeIfPresent([TimerStep].self, forKey: .steps) ?? [],
            rounds: max(1, try values.decodeIfPresent(Int.self, forKey: .rounds) ?? 1),
            breathingMinutes: max(1, try values.decodeIfPresent(Int.self, forKey: .breathingMinutes) ?? 15)
        )
        let range = Self.breathPhaseRange
        if let inhale = try values.decodeIfPresent(Int.self, forKey: .inhaleSeconds),
           let exhale = try values.decodeIfPresent(Int.self, forKey: .exhaleSeconds) {
            inhaleSeconds = min(range.upperBound, max(range.lowerBound, inhale))
            exhaleSeconds = min(range.upperBound, max(range.lowerBound, exhale))
        } else if let rate = try values.decodeIfPresent(Int.self, forKey: .breathsPerMinute) {
            // Older saves: a third of each breath in, the rest out, as the app used to time it.
            let cycle = 60 / min(6, max(4, rate))
            inhaleSeconds = Int((Double(cycle) / 3).rounded())
            exhaleSeconds = cycle - inhaleSeconds
        }
        // An interval sequence with no usable steps would divide by zero when played.
        if kind == .intervals && (steps.isEmpty || steps.contains { $0.seconds <= 0 }) {
            throw DecodingError.dataCorruptedError(forKey: .steps, in: values,
                                                   debugDescription: "Interval sequence has no playable steps")
        }
    }
}

struct TimelinePosition: Equatable {
    let step: Int
    let round: Int
    let startedAt: Double
    let endsAt: Double
}

extension TimerSequence {
    func position(at elapsed: Double) -> TimelinePosition? {
        let elapsed = max(0, elapsed)
        guard elapsed < Double(totalSeconds) else { return nil }
        switch kind {
        case .intervals:
            let roundLength = Double(totalSeconds / rounds)
            let round = Int(elapsed / roundLength)
            var start = Double(round) * roundLength
            for (index, step) in steps.enumerated() {
                let end = start + Double(step.seconds)
                if elapsed < end {
                    return .init(step: index, round: round, startedAt: start, endsAt: end)
                }
                start = end
            }
            return nil
        case .breathing:
            let total = Double(totalSeconds)
            let round = Int(elapsed / cycleSeconds)
            let start = Double(round) * cycleSeconds
            let inhaleEnd = min(start + Double(inhaleSeconds), total)
            if elapsed < inhaleEnd {
                return .init(step: 0, round: round, startedAt: start, endsAt: inhaleEnd)
            }
            return .init(step: 1, round: round, startedAt: inhaleEnd, endsAt: min(start + cycleSeconds, total))
        }
    }

    func label(for position: TimelinePosition) -> String {
        kind == .intervals ? steps[position.step].name : (position.step == 0 ? "Inhale" : "Hum out")
    }
}

func clockString(_ seconds: Int) -> String {
    if seconds >= 3600 {
        return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
    return String(format: "%02d:%02d", seconds / 60, seconds % 60)
}

func durationLabel(_ seconds: Int) -> String {
    if seconds >= 3600 {
        return seconds % 3600 == 0 ? "\(seconds / 3600) hr" : "\(seconds / 3600) hr \(seconds % 3600 / 60) min"
    }
    if seconds < 60 { return "\(seconds) sec" }
    return seconds % 60 == 0 ? "\(seconds / 60) min" : "\(seconds / 60) min \(seconds % 60) sec"
}
