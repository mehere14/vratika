import CoreData
import Foundation
import SwiftData

// CloudKit cannot enforce unique attributes. Resolve concurrent inserts by logical identity and
// retain deletions so an older copy cannot bring back a deleted item or completed checkmark.
private protocol LibraryRecord: PersistentModel {
    var modifiedAt: Date { get set }
    var revision: UUID { get set }
}

extension SequenceRecord: LibraryRecord {}
extension HabitRecord: LibraryRecord {}
extension CompletionRecord: LibraryRecord {}

@Model
final class SequenceRecord {
    var itemID = UUID()
    var modifiedAt = Date.distantPast
    var revision = UUID()
    var order = 0
    var deleted = false
    var name = ""
    var symbol = "timer"
    var color = "peach"
    var kind = "intervals"
    var rounds = 1
    var breathingMinutes = 15
    var inhaleSeconds = 4
    var exhaleSeconds = 8
    // Steps are ordered and edited with their timer, so they sync in the same record.
    var orderedSteps: Data?

    init(itemID: UUID) { self.itemID = itemID }

    func update(from value: TimerSequence) throws {
        name = value.name
        symbol = value.symbol
        color = value.color
        kind = value.kind.rawValue
        rounds = value.rounds
        breathingMinutes = value.breathingMinutes
        inhaleSeconds = value.inhaleSeconds
        exhaleSeconds = value.exhaleSeconds
        orderedSteps = try JSONEncoder().encode(value.steps)
    }

    func sequence() throws -> TimerSequence {
        let steps = try orderedSteps.map { try JSONDecoder().decode([TimerStep].self, from: $0) } ?? []
        return TimerSequence(id: itemID, name: name, symbol: symbol, color: color,
                             kind: SequenceKind(rawValue: kind) ?? .intervals, steps: steps, rounds: rounds,
                             breathingMinutes: breathingMinutes, inhaleSeconds: inhaleSeconds,
                             exhaleSeconds: exhaleSeconds)
    }
}

@Model
final class HabitRecord {
    var itemID = UUID()
    var modifiedAt = Date.distantPast
    var revision = UUID()
    var order = 0
    var deleted = false
    var name = ""
    var symbol = "checkmark.circle"
    var color = "emerald"

    init(itemID: UUID) { self.itemID = itemID }
}

@Model
final class CompletionRecord {
    var itemID = UUID()
    var day = ""
    var modifiedAt = Date.distantPast
    var revision = UUID()
    var completedAt = Date.distantPast
    var done = false

    init(itemID: UUID, day: String) {
        self.itemID = itemID
        self.day = day
    }
}

struct LibrarySnapshot {
    var sequences = TimerSequence.examples
    var habits = Habit.examples
    var log = ActivityLog()
}

@MainActor
final class TimerLibrary {
    private static let models: [any PersistentModel.Type] = [SequenceRecord.self, HabitRecord.self, CompletionRecord.self]

    private enum EditError: LocalizedError {
        case itemDeleted

        var errorDescription: String? { "This item was deleted before your changes could be saved." }
    }

    private struct CompletionKey: Hashable {
        let day: String
        let itemID: UUID
    }

    private let container: ModelContainer

    init(configuration: ModelConfiguration = ModelConfiguration("Vratika")) throws {
        container = try ModelContainer(for: Schema(Self.models), configurations: configuration)
    }

    #if DEBUG
    /// Initialize the development schema from the same model types using a disposable local store.
    static func initializeCloudKitSchema() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        guard let containerID = ModelConfiguration("Vratika").cloudKitContainerIdentifier else {
            throw CocoaError(.fileReadNoPermission, userInfo: [
                NSLocalizedDescriptionKey: "Run the schema initializer from a signed build with CloudKit enabled."
            ])
        }
        guard let model = NSManagedObjectModel.makeManagedObjectModel(for: models) else {
            throw CocoaError(.persistentStoreInvalidType)
        }
        let description = NSPersistentStoreDescription(url: directory.appendingPathComponent("Schema.store"))
        description.shouldAddStoreAsynchronously = false
        description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: containerID)
        let cloudStore = NSPersistentCloudKitContainer(name: "VratikaSchema", managedObjectModel: model)
        cloudStore.persistentStoreDescriptions = [description]
        var loadError: Error?
        cloudStore.loadPersistentStores { _, error in loadError = error }
        if let loadError { throw loadError }
        let coordinator = cloudStore.persistentStoreCoordinator
        defer {
            for store in coordinator.persistentStores { try? coordinator.remove(store) }
        }
        try cloudStore.initializeCloudKitSchema()
    }
    #endif

    func read() throws -> LibrarySnapshot {
        try withRecords { snapshot, _, _, _, _ in snapshot }
    }

    func edit(_ change: (inout LibrarySnapshot) -> Void) throws -> LibrarySnapshot {
        try withRecords { previous, sequences, habits, completions, context in
            var updated = previous
            change(&updated)
            return try save(updated, replacing: previous, sequences: sequences, habits: habits,
                            completions: completions, at: Date(), context: context)
        }
    }

    private func withRecords<T>(_ action: (LibrarySnapshot, [UUID: SequenceRecord], [UUID: HabitRecord],
                                           [CompletionKey: CompletionRecord], ModelContext) throws -> T) throws -> T {
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let sequences = newest(try context.fetch(FetchDescriptor<SequenceRecord>()), keyedBy: \.itemID)
        let habits = newest(try context.fetch(FetchDescriptor<HabitRecord>()), keyedBy: \.itemID)
        let completions = newest(try context.fetch(FetchDescriptor<CompletionRecord>()),
                                 keyedBy: { CompletionKey(day: $0.day, itemID: $0.itemID) })

        var snapshot = LibrarySnapshot()
        var items = Dictionary(uniqueKeysWithValues: snapshot.sequences.enumerated().map { ($1.id, (order: $0, value: $1)) })
        for record in sequences.values {
            items[record.itemID] = record.deleted ? nil : (record.order, try record.sequence())
        }
        snapshot.sequences = items.values.sorted { ($0.order, $0.value.id.uuidString) < ($1.order, $1.value.id.uuidString) }.map { $0.value }

        var routines = Dictionary(uniqueKeysWithValues: snapshot.habits.enumerated().map { ($1.id, (order: $0, value: $1)) })
        for record in habits.values {
            routines[record.itemID] = record.deleted ? nil : (record.order, Habit(id: record.itemID, name: record.name, symbol: record.symbol, color: record.color))
        }
        snapshot.habits = routines.values.sorted { ($0.order, $0.value.id.uuidString) < ($1.order, $1.value.id.uuidString) }.map { $0.value }

        let itemIDs = Set(items.keys).union(routines.keys)
        for record in completions.values.sorted(by: { ($0.completedAt, $0.revision.uuidString) < ($1.completedAt, $1.revision.uuidString) }) {
            if record.done && itemIDs.contains(record.itemID) { snapshot.log.add(record.itemID, on: record.day) }
        }
        return try action(snapshot, sequences, habits, completions, context)
    }

    private func save(_ updated: LibrarySnapshot, replacing previous: LibrarySnapshot,
                      sequences: [UUID: SequenceRecord], habits: [UUID: HabitRecord],
                      completions: [CompletionKey: CompletionRecord], at date: Date,
                      context: ModelContext) throws -> LibrarySnapshot {
        let oldTimers = Dictionary(uniqueKeysWithValues: previous.sequences.map { ($0.id, $0) })
        let oldHabits = Dictionary(uniqueKeysWithValues: previous.habits.map { ($0.id, $0) })
        let newTimerIDs = Set(updated.sequences.map(\.id))
        let newHabitIDs = Set(updated.habits.map(\.id))
        let nextTimerOrder = max(sequences.values.map(\.order).max() ?? 0, TimerSequence.examples.count - 1) + 1
        let nextHabitOrder = max(habits.values.map(\.order).max() ?? 0, Habit.examples.count - 1) + 1

        for (index, value) in updated.sequences.enumerated() where oldTimers[value.id] != value {
            let record = sequences[value.id] ?? SequenceRecord(itemID: value.id)
            guard !record.deleted else { throw EditError.itemDeleted }
            if record.modelContext == nil {
                record.order = TimerSequence.examples.firstIndex { $0.id == value.id } ?? (nextTimerOrder + index)
                context.insert(record)
            }
            try record.update(from: value)
            revise(record, at: date)
        }
        for id in oldTimers.keys where !newTimerIDs.contains(id) {
            let record = sequences[id] ?? SequenceRecord(itemID: id)
            if record.modelContext == nil { context.insert(record) }
            record.deleted = true
            revise(record, at: date)
        }
        for (index, value) in updated.habits.enumerated() where oldHabits[value.id] != value {
            let record = habits[value.id] ?? HabitRecord(itemID: value.id)
            guard !record.deleted else { throw EditError.itemDeleted }
            if record.modelContext == nil {
                record.order = Habit.examples.firstIndex { $0.id == value.id } ?? (nextHabitOrder + index)
                context.insert(record)
            }
            record.name = value.name
            record.symbol = value.symbol
            record.color = value.color
            revise(record, at: date)
        }
        for id in oldHabits.keys where !newHabitIDs.contains(id) {
            let record = habits[id] ?? HabitRecord(itemID: id)
            if record.modelContext == nil { context.insert(record) }
            record.deleted = true
            revise(record, at: date)
        }
        for day in Set(previous.log.days.keys).union(updated.log.days.keys) {
            let before = previous.log.items(on: day)
            let after = updated.log.items(on: day)
            for (index, id) in after.enumerated() where !before.contains(id) {
                let key = CompletionKey(day: day, itemID: id)
                let record = completions[key] ?? CompletionRecord(itemID: id, day: day)
                if record.modelContext == nil { context.insert(record) }
                record.completedAt = date.addingTimeInterval(Double(index) / 1_000_000)
                record.done = true
                revise(record, at: date)
            }
            for id in before where !after.contains(id) {
                let key = CompletionKey(day: day, itemID: id)
                guard let record = completions[key] else { continue }
                record.done = false
                revise(record, at: date)
            }
        }
        if context.hasChanges { try context.save() }
        return updated
    }

    private func newest<Record: LibraryRecord, Key: Hashable>(_ records: [Record], keyedBy key: (Record) -> Key) -> [Key: Record] {
        Dictionary(records.map { (key($0), $0) }, uniquingKeysWith: {
            ($0.modifiedAt, $0.revision.uuidString) > ($1.modifiedAt, $1.revision.uuidString) ? $0 : $1
        })
    }

    private func revise(_ record: some LibraryRecord, at date: Date) {
        record.modifiedAt = date
        record.revision = UUID()
    }
}
