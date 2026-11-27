import Foundation

/// Something you either did today or didn't: a walk, a workout, a supplement. No clock involved.
struct Habit: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var symbol: String
    var color: String

    static func blank() -> Self { .init(name: "", symbol: "checkmark.circle", color: "emerald") }

    static let examples: [Self] = [
        .init(id: UUID(uuidString: "7B6BF01B-442F-462A-AF58-C4A012848004")!, name: "Walk", symbol: "figure.walk", color: "emerald"),
        .init(id: UUID(uuidString: "7B6BF01B-442F-462A-AF58-C4A012848005")!, name: "Magnesium glycinate", symbol: "pills", color: "indigo")
    ]

    /// Icons offered in the habit editor.
    static let symbols = [
        "checkmark.circle", "figure.walk", "figure.run", "figure.yoga", "dumbbell", "bicycle",
        "pills", "drop", "leaf", "cup.and.saucer", "bed.double", "book",
        "pencil", "music.note", "sun.max", "moon", "heart", "brain.head.profile"
    ]
}

/// Which items (timers and habits, by id) were done on which calendar day.
struct ActivityLog: Codable, Equatable {
    /// Day key ("2026-11-26") to the ids done that day, in the order they were done.
    private(set) var days: [String: [UUID]] = [:]

    func items(on day: String) -> [UUID] { days[day] ?? [] }

    func contains(_ id: UUID, on day: String) -> Bool { items(on: day).contains(id) }

    mutating func add(_ id: UUID, on day: String) {
        guard !contains(id, on: day) else { return }
        days[day, default: []].append(id)
    }

    mutating func remove(_ id: UUID, on day: String) {
        days[day]?.removeAll { $0 == id }
        if days[day]?.isEmpty == true { days[day] = nil }
    }

    /// Forget an item entirely, e.g. when it is deleted.
    mutating func purge(_ id: UUID) {
        for day in days.keys { remove(id, on: day) }
    }

    static func key(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

/// How a calendar day is split between `count` colours: 1 fills it, 2 and 3 are bars, 4 is 2×2,
/// 5 is five bars, 6 is 3×2, and in general the most even grid, falling back to bars for primes.
func dayGrid(_ count: Int) -> (rows: Int, columns: Int) {
    guard count > 3 else { return (1, max(1, count)) }
    var rows = Int(Double(count).squareRoot())
    while rows > 1 && count % rows != 0 { rows -= 1 }
    return (rows, count / rows)
}
