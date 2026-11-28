import Combine
import CoreData
import Foundation
import SwiftData
#if os(macOS)
import AppKit
#else
import AudioToolbox
import UIKit
#endif

enum LaunchMode: String, CaseIterable, Identifiable {
    case fullscreen = "Full screen"
    case minimized = "Minimized"
    case windowed = "Windowed"

    var id: Self { self }
}

@MainActor
final class TimerStore: ObservableObject {
    enum Status { case ready, running, paused, finished }
    private enum Cue: String, CaseIterable { case finished = "Glass", breath = "Pop", step = "Tink" }

    @Published private(set) var sequences: [TimerSequence] = []
    @Published private(set) var selectedID: UUID?
    @Published private(set) var status: Status = .ready
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var habits: [Habit] = []
    @Published private(set) var log = ActivityLog()
    @Published private(set) var todayDate: Date
    @Published private(set) var startupFailure: String?
    @Published var storageError: String?
    @Published var sounds: Bool {
        didSet { defaults.set(sounds, forKey: "sounds") }
    }
    @Published var launchMode: LaunchMode {
        didSet { defaults.set(launchMode.rawValue, forKey: "launchMode") }
    }

    private let defaults: UserDefaults
    private let now: () -> Double
    private var library: TimerLibrary?
    private var libraryChanges: AnyCancellable?
    private var dateChanges: AnyCancellable?
    private var playingSequence: TimerSequence?
    private var beganAt: Double?
    private var tickTimer: Timer?
    private var offset: Double = 0
    private var lastPosition: TimelinePosition?
    private var loggedThisRun = false
    #if os(macOS)
    private var backgroundActivity: NSObjectProtocol?
    #else
    private static let soundIDs: [Cue: SystemSoundID] = Dictionary(uniqueKeysWithValues: Cue.allCases.compactMap { cue in
        guard let url = Bundle.main.url(forResource: cue.rawValue, withExtension: "wav", subdirectory: "Sounds") else { return nil }
        var id: SystemSoundID = 0
        guard AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError else { return nil }
        return (cue, id)
    })
    #endif

    // A running timer catches up from wall-clock time after sleep or suspension.
    init(defaults: UserDefaults = .standard, now: @escaping () -> Double = { Date().timeIntervalSince1970 },
         configuration: ModelConfiguration = ModelConfiguration("Vratika")) {
        self.defaults = defaults
        self.now = now
        todayDate = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: now()))
        sounds = defaults.object(forKey: "sounds") as? Bool ?? true
        launchMode = defaults.string(forKey: "launchMode").flatMap(LaunchMode.init(rawValue:)) ?? .fullscreen
        selectedID = defaults.string(forKey: "selected").flatMap(UUID.init(uuidString:))

        do {
            let library = try TimerLibrary(configuration: configuration)
            try importPreferences(into: library)
            self.library = library
            display(try library.read())
            observeLibraryChanges()
        } catch {
            startupFailure = error.localizedDescription
        }
        observeDateChanges()
    }

    private func importPreferences(into library: TimerLibrary) throws {
        let importedKey = "importedPreferencesIntoSwiftData"
        guard !defaults.bool(forKey: importedKey) else { return }
        var legacyTimers: [TimerSequence]?
        if let data = defaults.data(forKey: "sequences") {
            let loaded = Self.decodeLibrary(data)
            if loaded.complete || !loaded.sequences.isEmpty { legacyTimers = loaded.sequences }
            if !loaded.complete && defaults.data(forKey: Self.backupKey) == nil {
                defaults.set(data, forKey: Self.backupKey)
            }
        }
        let legacyHabits = Self.load([Habit].self, key: "habits", from: defaults)
        let legacyLog = Self.load(ActivityLog.self, key: "activity", from: defaults)
        if legacyTimers != nil || legacyHabits != nil || legacyLog != nil {
            _ = try library.edit { snapshot in
                if let legacyTimers {
                    let starters = Set(TimerSequence.examples.map(\.id))
                    snapshot.sequences.removeAll { starters.contains($0.id) }
                    for timer in legacyTimers where !snapshot.sequences.contains(where: { $0.id == timer.id }) {
                        snapshot.sequences.append(timer)
                    }
                }
                if let legacyHabits {
                    let starters = Set(Habit.examples.map(\.id))
                    snapshot.habits.removeAll { starters.contains($0.id) }
                    for habit in legacyHabits where !snapshot.habits.contains(where: { $0.id == habit.id }) {
                        snapshot.habits.append(habit)
                    }
                }
                for (day, ids) in legacyLog?.days ?? [:] {
                    for id in ids { snapshot.log.add(id, on: day) }
                }
            }
        }
        defaults.set(true, forKey: importedKey)
    }

    private func observeLibraryChanges() {
        let notifications = NotificationCenter.default
        let imports = notifications.publisher(for: NSPersistentCloudKitContainer.eventChangedNotification)
            .filter { notification in
                guard let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                    as? NSPersistentCloudKitContainer.Event else { return false }
                return event.type == .import && event.succeeded && event.endDate != nil
            }
        libraryChanges = Publishers.Merge(
            imports,
            notifications.publisher(for: .NSPersistentStoreRemoteChange)
        )
        .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
        .sink { [weak self] _ in self?.reloadLibrary() }
    }

    private func observeDateChanges() {
        let notifications = NotificationCenter.default
        #if os(macOS)
        let didBecomeActive = NSApplication.didBecomeActiveNotification
        let resume = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
        #else
        let didBecomeActive = UIApplication.didBecomeActiveNotification
        let resume = notifications.publisher(for: UIApplication.significantTimeChangeNotification)
        #endif
        dateChanges = Publishers.Merge3(
            notifications.publisher(for: didBecomeActive),
            notifications.publisher(for: .NSCalendarDayChanged),
            resume
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] notification in
            guard let self else { return }
            refreshDate()
            if notification.name == didBecomeActive { reloadLibrary() }
            tick()
        }
    }

    private func reloadLibrary() {
        guard let library else { return }
        do { display(try library.read()) }
        catch { storageError = error.localizedDescription }
    }

    @discardableResult
    private func editLibrary(_ change: (inout LibrarySnapshot) -> Void) -> Bool {
        guard let library else { return false }
        do {
            display(try library.edit(change))
            return true
        } catch {
            storageError = error.localizedDescription
            return false
        }
    }

    private func display(_ snapshot: LibrarySnapshot) {
        if sequences != snapshot.sequences { sequences = snapshot.sequences }
        if habits != snapshot.habits { habits = snapshot.habits }
        if log != snapshot.log { log = snapshot.log }
        if !sequences.contains(where: { $0.id == selectedID }) {
            reset()
            setSelection(sequences.first?.id)
        }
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

    var today: String { ActivityLog.key(for: todayDate) }

    private func refreshDate() {
        let day = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: now()))
        if day != todayDate { todayDate = day }
    }

    func isDone(_ id: UUID, on day: String? = nil) -> Bool { log.contains(id, on: day ?? today) }

    func toggleHabit(_ habit: Habit, on day: String? = nil) {
        if day == nil { refreshDate() }
        let day = day ?? today
        let done = !log.contains(habit.id, on: day)
        editLibrary { snapshot in
            guard snapshot.habits.contains(where: { $0.id == habit.id }) else { return }
            if done { snapshot.log.add(habit.id, on: day) }
            else { snapshot.log.remove(habit.id, on: day) }
        }
    }

    func save(_ habit: Habit) {
        editLibrary { snapshot in
            if let index = snapshot.habits.firstIndex(where: { $0.id == habit.id }) {
                snapshot.habits[index] = habit
            } else {
                snapshot.habits.append(habit)
            }
        }
    }

    func delete(_ habit: Habit) {
        editLibrary {
            $0.habits.removeAll { $0.id == habit.id }
            $0.log.purge(habit.id)
        }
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

    var selected: TimerSequence? { playingSequence ?? sequences.first { $0.id == selectedID } }
    var position: TimelinePosition? { selected?.position(at: elapsed) }
    var isActive: Bool { status == .running || status == .paused }

    func select(_ sequence: TimerSequence) {
        guard sequence.id != selectedID else { return }
        reset()
        setSelection(sequence.id)
    }

    func save(_ sequence: TimerSequence) {
        guard editLibrary({ snapshot in
            if let index = snapshot.sequences.firstIndex(where: { $0.id == sequence.id }) {
                snapshot.sequences[index] = sequence
            } else {
                snapshot.sequences.append(sequence)
            }
        }), sequences.contains(where: { $0.id == sequence.id }) else { return }
        reset()
        setSelection(sequence.id)
    }

    func delete(_ sequence: TimerSequence) {
        editLibrary {
            $0.sequences.removeAll { $0.id == sequence.id }
            $0.log.purge(sequence.id)
        }
    }

    func toggle() {
        guard selected != nil else { return }
        switch status {
        case .running:
            tick()
            guard status == .running else { return }
            offset = elapsed
            endClock()
            status = .paused
        case .ready, .paused, .finished:
            if status == .finished { reset() }
            guard let sequence = self.selected else { return }
            playingSequence = sequence
            lastPosition = sequence.position(at: offset)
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
        playingSequence = nil
        loggedThisRun = false
        status = .ready
    }

    private func updateElapsed(_ value: Double, sequence: TimerSequence) {
        elapsed = min(Double(sequence.totalSeconds), value)
        // A run counts for the day only when it finishes.
        if !loggedThisRun && elapsed >= Double(sequence.totalSeconds) {
            refreshDate()
            let day = today
            loggedThisRun = editLibrary { snapshot in
                guard snapshot.sequences.contains(where: { $0.id == sequence.id }) else { return }
                snapshot.log.add(sequence.id, on: day)
            }
            // A deletion imported while the clock was running can reset the selection.
            guard selectedID == sequence.id else { return }
        }
        let current = sequence.position(at: elapsed)
        if current == nil {
            endClock()
            status = .finished
            playSound(.finished)
        } else if current != lastPosition {
            playSound(sequence.kind == .breathing ? .breath : .step)
        }
        lastPosition = current
    }

    private func startClock() {
        #if os(macOS)
        // .userInitiated also disables idle system sleep and App Nap, so cues keep firing on time.
        backgroundActivity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiated, reason: "Keep timer cues on time"
        )
        #else
        UIApplication.shared.isIdleTimerDisabled = true
        #endif
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.005
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func endClock() {
        #if os(iOS)
        let wasRunning = tickTimer != nil
        #endif
        beganAt = nil
        tickTimer?.invalidate()
        tickTimer = nil
        #if os(macOS)
        if let activity = backgroundActivity {
            ProcessInfo.processInfo.endActivity(activity)
            backgroundActivity = nil
        }
        #else
        if wasRunning { UIApplication.shared.isIdleTimerDisabled = false }
        #endif
    }

    private func playSound(_ cue: Cue) {
        guard sounds else { return }
        #if os(macOS)
        NSSound(named: cue.rawValue)?.play()
        #else
        if let id = Self.soundIDs[cue] { AudioServicesPlaySystemSound(id) }
        #endif
    }

    private func setSelection(_ id: UUID?) {
        selectedID = id
        defaults.set(id?.uuidString, forKey: "selected")
    }

}
