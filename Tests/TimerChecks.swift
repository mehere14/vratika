import AppKit
import Combine
import Foundation
import SwiftData

@main
struct TimerChecks {
    @MainActor
    static func main() {
        let workout = TimerSequence.examples[0]
        precondition(workout.totalSeconds == 720)
        precondition(workout.position(at: 119.99)?.step == 0)
        precondition(workout.position(at: 120)?.step == 1)
        precondition(workout.position(at: 180)?.round == 1)
        precondition(workout.position(at: 719.99)?.round == 3)
        precondition(workout.position(at: 720) == nil)

        var breathing = TimerSequence.examples[1]
        precondition(breathing.inhaleSeconds == 4 && breathing.exhaleSeconds == 8 && breathing.breathCount == 75)
        for (inhaleLength, exhaleLength) in [(4, 8), (3, 7), (5, 10), (6, 6), (4, 6), (7, 11)] {
            breathing.inhaleSeconds = inhaleLength
            breathing.exhaleSeconds = exhaleLength
            precondition(breathing.totalSeconds == 900)
            for breath in 0..<breathing.breathCount {
                let start = Double(breath) * breathing.cycleSeconds
                let inhale = breathing.position(at: start)!
                precondition(inhale.round == breath && inhale.step == 0)
                guard inhale.endsAt < 900 else { continue }
                precondition(inhale.endsAt == min(900, start + Double(inhaleLength)))
                let exhale = breathing.position(at: inhale.endsAt)!
                precondition(exhale.round == breath && exhale.step == 1)
                precondition(exhale.endsAt == min(900, start + breathing.cycleSeconds))
            }
            precondition(breathing.position(at: 900) == nil)
        }

        // Saves from before inhale and exhale were configurable carry a breaths-per-minute rate.
        for (rate, inhale, exhale) in [(4, 5, 10), (5, 4, 8), (6, 3, 7)] {
            let json = #"{"name":"Old","kind":"breathing","breathingMinutes":10,"breathsPerMinute":\#(rate)}"#
            let old = try! JSONDecoder().decode(TimerSequence.self, from: Data(json.utf8))
            precondition(old.inhaleSeconds == inhale && old.exhaleSeconds == exhale)
            let again = try! JSONDecoder().decode(TimerSequence.self, from: try! JSONEncoder().encode(old))
            precondition(again == old)
        }

        let storage = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        func database(_ name: String) -> ModelConfiguration {
            ModelConfiguration(name, url: storage.appendingPathComponent(name + ".store"), cloudKitDatabase: .none)
        }

        let suite = "local.namedtimers.checks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var time: Double = 100
        let store = TimerStore(defaults: defaults, now: { time }, configuration: database("playback"))
        store.sounds = false
        precondition(store.launchMode == .fullscreen && store.selected?.name == workout.name)
        store.toggle()
        time += 125
        store.tick()
        precondition(store.position?.step == 1 && store.elapsed == 125)
        store.toggle()
        time += 20
        store.tick()
        precondition(store.status == .paused && store.elapsed == 125)
        store.skip()
        precondition(store.status == .paused && store.position?.round == 1 && store.elapsed == 180)
        store.toggle()
        time += 60
        store.tick()
        precondition(store.elapsed == 240 && store.status == .running)
        time += 600
        store.tick()
        precondition(store.status == .finished && store.elapsed == 720)
        store.toggle()
        precondition(store.status == .running && store.elapsed == 0)
        store.reset()

        var custom = TimerSequence.blank()
        custom.name = "Custom routine"
        custom.steps = [.init(name: "Work", seconds: 37), .init(name: "Rest", seconds: 12)]
        custom.rounds = 2
        store.save(custom)
        store.launchMode = .minimized
        let reopened = TimerStore(defaults: defaults, configuration: database("playback"))
        precondition(reopened.selected == custom && reopened.selected?.totalSeconds == 98)
        precondition(!reopened.sounds && reopened.launchMode == .minimized)
        reopened.delete(custom)
        precondition(reopened.sequences.count == 3 && reopened.selected?.name == workout.name)
        for example in reopened.sequences { reopened.delete(example) }
        let empty = TimerStore(defaults: defaults, configuration: database("playback"))
        precondition(empty.sequences.isEmpty && empty.selected == nil)

        // A library that cannot be read is kept, never overwritten with the starter examples.
        let damaged = Data("not json".utf8)
        defaults.set(damaged, forKey: "sequences")
        defaults.removeObject(forKey: "importedPreferencesIntoSwiftData")
        let recovered = TimerStore(defaults: defaults, configuration: database("damaged-timers"))
        precondition(recovered.sequences.count == TimerSequence.examples.count)
        precondition(defaults.data(forKey: "sequences") == damaged)
        precondition(defaults.data(forKey: TimerStore.backupKey) == damaged)

        // One damaged entry does not take the others with it, and older saves without newer fields load.
        let mixed = Data(#"[{"name":"Old save","steps":[{"name":"Go","seconds":30}]},{"oops":1}]"#.utf8)
        let partial = TimerStore.decodeLibrary(mixed)
        precondition(!partial.complete && partial.sequences.count == 1)
        precondition(partial.sequences[0].kind == .intervals && partial.sequences[0].rounds == 1)
        precondition(partial.sequences[0].totalSeconds == 30)
        // Day cells split into the agreed grids.
        let grids = [1: (1, 1), 2: (1, 2), 3: (1, 3), 4: (2, 2), 5: (1, 5), 6: (2, 3), 7: (1, 7), 8: (2, 4), 9: (3, 3), 12: (3, 4)]
        for (count, grid) in grids { precondition(dayGrid(count) == grid) }

        // Habits tick on and off for a day, and timer runs are logged once a minute has passed.
        let logSuite = "local.namedtimers.log.\(UUID().uuidString)"
        let logDefaults = UserDefaults(suiteName: logSuite)!
        defer { logDefaults.removePersistentDomain(forName: logSuite) }
        var clock = Date(timeIntervalSince1970: 1_800_000_000).timeIntervalSince1970
        let tracker = TimerStore(defaults: logDefaults, now: { clock }, configuration: database("activity"))
        tracker.sounds = false
        precondition(tracker.habits == Habit.examples)
        let walk = tracker.habits[0]
        tracker.toggleHabit(walk)
        precondition(tracker.isDone(walk.id))
        tracker.toggleHabit(walk, on: "2026-11-01")
        tracker.toggleHabit(walk, on: "2026-11-01")
        precondition(!tracker.isDone(walk.id, on: "2026-11-01"))
        let timer = tracker.selected!
        tracker.toggle()
        clock += 30
        tracker.tick()
        precondition(!tracker.isDone(timer.id))
        clock += 31
        tracker.tick()
        precondition(!tracker.isDone(timer.id))
        clock += Double(timer.totalSeconds)
        tracker.tick()
        precondition(tracker.status == .finished)
        precondition(tracker.isDone(timer.id) && tracker.log.items(on: tracker.today) == [walk.id, timer.id])
        tracker.reset()

        // Foregrounding an idle app and staying open through midnight both advance the shared day.
        func postDateChange(_ notification: Notification.Name, expecting day: String) {
            var updates: [Date] = []
            let observation = tracker.$todayDate.dropFirst().sink { updates.append($0) }
            defer { observation.cancel() }
            NotificationCenter.default.post(name: notification, object: nil)
            let deadline = Date(timeIntervalSinceNow: 1)
            while tracker.today != day && Date() < deadline {
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
            }
            precondition(tracker.today == day && updates == [tracker.todayDate])
        }
        let calendar = Calendar.current
        func localTime(day: Int, hour: Int, minute: Int = 0) -> Double {
            calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
                .timeIntervalSince1970
        }
        clock = localTime(day: 29, hour: 23)
        tracker.toggleHabit(walk)
        clock = localTime(day: 30, hour: 0)
        postDateChange(NSApplication.didBecomeActiveNotification, expecting: "2026-11-30")
        precondition(!tracker.isDone(walk.id) && tracker.isDone(walk.id, on: "2026-11-29"))

        clock = localTime(day: 30, hour: 23, minute: 59)
        tracker.toggle()
        clock += Double(timer.totalSeconds)
        postDateChange(.NSCalendarDayChanged, expecting: "2026-12-01")
        precondition(tracker.status == .finished && tracker.isDone(timer.id))
        precondition(!tracker.isDone(timer.id, on: "2026-11-30"))

        let reloaded = TimerStore(defaults: logDefaults, now: { clock }, configuration: database("activity"))
        precondition(reloaded.log == tracker.log && reloaded.habits == tracker.habits)
        reloaded.delete(walk)
        precondition(!reloaded.isDone(walk.id) && reloaded.habits.count == 1)

        // An unreadable log is set aside, not overwritten.
        logDefaults.set(Data("bad".utf8), forKey: "activity")
        logDefaults.removeObject(forKey: "importedPreferencesIntoSwiftData")
        let afterDamage = TimerStore(defaults: logDefaults, now: { clock }, configuration: database("damaged-log"))
        precondition(afterDamage.log == ActivityLog() && logDefaults.data(forKey: "activity.unreadableBackup") == Data("bad".utf8))

        // Legacy IDs and date keys survive import. A new launch must not replay the old preferences.
        let oldHabit = Habit(name: "Legacy habit", symbol: "leaf", color: "mint")
        let oldDay = "2026-11-02"
        var oldLog = ActivityLog()
        oldLog.add(custom.id, on: oldDay)
        oldLog.add(oldHabit.id, on: oldDay)
        defaults.removeObject(forKey: "importedPreferencesIntoSwiftData")
        defaults.set(try! JSONEncoder().encode([custom]), forKey: "sequences")
        defaults.set(try! JSONEncoder().encode([oldHabit]), forKey: "habits")
        defaults.set(try! JSONEncoder().encode(oldLog), forKey: "activity")
        defaults.set(custom.id.uuidString, forKey: "selected")
        let imported = TimerStore(defaults: defaults, configuration: database("import"))
        precondition(imported.sequences == [custom] && imported.selected == custom)
        precondition(imported.habits == [oldHabit] && imported.log == oldLog)
        imported.delete(custom)
        imported.toggleHabit(oldHabit, on: oldDay)
        let importedAgain = TimerStore(defaults: defaults, configuration: database("import"))
        precondition(importedAgain.sequences.isEmpty && importedAgain.log == ActivityLog())
        precondition(importedAgain.habits == [oldHabit])
        imported.save(custom)
        precondition(imported.storageError != nil && imported.sequences.isEmpty)

        print("Passed interval, breath cadence, playback, SwiftData persistence, migration, recovery, habit and activity-log checks.")
    }
}
