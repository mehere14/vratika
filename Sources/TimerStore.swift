import AppKit
import Combine
import Foundation

enum LaunchMode: String, CaseIterable, Identifiable {
    case fullscreen = "Full screen"
    case minimized = "Minimized"
    case windowed = "Windowed"

    var id: Self { self }
}

@MainActor
final class TimerStore: ObservableObject {
    enum Status { case ready, running, paused, finished }

    @Published private(set) var sequences: [TimerSequence]
    @Published private(set) var selectedID: UUID?
    @Published private(set) var status: Status = .ready
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var habits: [Habit]
    @Published private(set) var log: ActivityLog
    @Published var sounds: Bool {
        didSet { defaults.set(sounds, forKey: "sounds") }
    }
    @Published var launchMode: LaunchMode {
        didSet { defaults.set(launchMode.rawValue, forKey: "launchMode") }
    }

    private let defaults: UserDefaults
    private let now: () -> Double
    private var beganAt: Double?
    private var tickTimer: Timer?
    private var backgroundActivity: NSObjectProtocol?
    private var offset: Double = 0
    private var lastPosition: TimelinePosition?
    private var wakeObserver: NSObjectProtocol?
    private var loggedThisRun = false

    // Wall-clock time keeps advancing while the Mac sleeps, unlike system uptime, so a timer
    // that spans a sleep resumes at the right point instead of stalling.
    init(defaults: UserDefaults = .standard, now: @escaping () -> Double = { Date().timeIntervalSince1970 }) {
        self.defaults = defaults
        self.now = now
        let library: [TimerSequence]
        if let data = defaults.data(forKey: "sequences") {
            let loaded = TimerStore.decodeLibrary(data)
            if loaded.complete {
                library = loaded.sequences
            } else {
                // Keep the unreadable original so a decoding problem never destroys the person's library.
                if defaults.data(forKey: TimerStore.backupKey) == nil {
                    defaults.set(data, forKey: TimerStore.backupKey)
                }
                library = loaded.sequences.isEmpty ? TimerSequence.examples : loaded.sequences
            }
        } else {
            library = TimerSequence.examples
            // Persist example IDs upon first launch so selection survives before the first edit.
            if let encoded = try? JSONEncoder().encode(library) {
                defaults.set(encoded, forKey: "sequences")
            }
        }
        habits = TimerStore.load([Habit].self, key: "habits", from: defaults) ?? Habit.examples
        log = TimerStore.load(ActivityLog.self, key: "activity", from: defaults) ?? ActivityLog()
        let previousID = defaults.string(forKey: "selected").flatMap(UUID.init(uuidString:))
        sequences = library
        selectedID = library.first(where: { $0.id == previousID })?.id ?? library.first?.id
        sounds = defaults.object(forKey: "sounds") as? Bool ?? true
        launchMode = defaults.string(forKey: "launchMode").flatMap(LaunchMode.init(rawValue:)) ?? .fullscreen
    }

    static let backupKey = "sequences.unreadableBackup"

    /// Reads a saved value. Missing data gives nil; unreadable data is copied aside first and never overwritten.
    private static func load<T: Decodable>(_ type: T.Type, key: String, from defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        if let value = try? JSONDecoder().decode(type, from: data) { return value }
        if defaults.data(forKey: key + ".unreadableBackup") == nil {
            defaults.set(data, forKey: key + ".unreadableBackup")
        }
        return nil
    }

    // MARK: Habits and the activity log

    var today: String { ActivityLog.key(for: Date(timeIntervalSince1970: now())) }

    func isDone(_ id: UUID, on day: String? = nil) -> Bool { log.contains(id, on: day ?? today) }

    func toggleHabit(_ habit: Habit, on day: String? = nil) {
        let day = day ?? today
        if log.contains(habit.id, on: day) { log.remove(habit.id, on: day) } else { log.add(habit.id, on: day) }
        persistLog()
    }

    func save(_ habit: Habit) {
        if let index = habits.firstIndex(where: { $0.id == habit.id }) { habits[index] = habit } else { habits.append(habit) }
        persistHabits()
    }

    func delete(_ habit: Habit) {
        habits.removeAll { $0.id == habit.id }
        log.purge(habit.id)
        persistHabits()
        persistLog()
    }

    private func persistHabits() {
        if let data = try? JSONEncoder().encode(habits) { defaults.set(data, forKey: "habits") }
    }

    private func persistLog() {
        if let data = try? JSONEncoder().encode(log) { defaults.set(data, forKey: "activity") }
    }

    /// Decodes each saved sequence on its own, so one damaged entry cannot take the rest with it.
    static func decodeLibrary(_ data: Data) -> (sequences: [TimerSequence], complete: Bool) {
        guard let entries = try? JSONDecoder().decode([LossySequence].self, from: data) else { return ([], false) }
        let sequences = entries.compactMap(\.value)
        return (sequences, sequences.count == entries.count)
    }

    private struct LossySequence: Decodable {
        let value: TimerSequence?
        init(from decoder: Decoder) throws { value = try? TimerSequence(from: decoder) }
    }

    var selected: TimerSequence? { sequences.first { $0.id == selectedID } }
    var position: TimelinePosition? { selected?.position(at: elapsed) }
    var isActive: Bool { status == .running || status == .paused }

    func select(_ sequence: TimerSequence) {
        guard sequence.id != selectedID else { return }
        reset()
        setSelection(sequence.id)
    }

    func save(_ sequence: TimerSequence) {
        let index = sequences.firstIndex { $0.id == sequence.id }
        if let index {
            sequences[index] = sequence
        } else {
            sequences.append(sequence)
        }
        reset()
        setSelection(sequence.id)
        persist()
    }

    func delete(_ sequence: TimerSequence) {
        sequences.removeAll { $0.id == sequence.id }
        log.purge(sequence.id)
        persistLog()
        if selectedID == sequence.id {
            reset()
            setSelection(sequences.first?.id)
        }
        persist()
    }

    func toggle() {
        guard let selected else { return }
        switch status {
        case .running:
            tick()
            guard status == .running else { return }
            offset = elapsed
            endClock()
            status = .paused
        case .ready, .paused, .finished:
            if status == .finished { reset() }
            lastPosition = selected.position(at: offset)
            beganAt = now()
            status = .running
            startClock()
        }
    }

    func tick() {
        guard let beganAt, let selected, status == .running else { return }
        updateElapsed(offset + max(0, now() - beganAt), sequence: selected)
    }

    func skip() {
        guard isActive, let selected else { return }
        tick()
        guard let position else { return }
        offset = position.endsAt
        if status == .running { beganAt = now() }
        updateElapsed(offset, sequence: selected)
    }

    func reset() {
        endClock()
        offset = 0
        elapsed = 0
        lastPosition = nil
        loggedThisRun = false
        status = .ready
    }

    private func updateElapsed(_ value: Double, sequence: TimerSequence) {
        elapsed = min(Double(sequence.totalSeconds), value)
        // A run counts for the day only when it finishes.
        if !loggedThisRun && elapsed >= Double(sequence.totalSeconds) {
            loggedThisRun = true
            log.add(sequence.id, on: today)
            persistLog()
        }
        let current = sequence.position(at: elapsed)
        if current == nil {
            endClock()
            status = .finished
            playSound("Glass")
        } else if current != lastPosition {
            playSound(sequence.kind == .breathing ? "Pop" : "Tink")
        }
        lastPosition = current
    }

    private func startClock() {
        // .userInitiated also disables idle system sleep and App Nap, so cues keep firing on time.
        backgroundActivity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiated, reason: "Keep timer cues on time"
        )
        // If the Mac sleeps anyway (lid closed, Apple menu > Sleep), catch up the moment it wakes.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.005
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func endClock() {
        beganAt = nil
        tickTimer?.invalidate()
        tickTimer = nil
        if let observer = wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            wakeObserver = nil
        }
        if let activity = backgroundActivity {
            ProcessInfo.processInfo.endActivity(activity)
            backgroundActivity = nil
        }
    }

    private func playSound(_ name: NSSound.Name) {
        guard sounds else { return }
        NSSound(named: name)?.play()
    }

    private func setSelection(_ id: UUID?) {
        selectedID = id
        defaults.set(id?.uuidString, forKey: "selected")
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(sequences) {
            defaults.set(data, forKey: "sequences")
        }
    }
}
