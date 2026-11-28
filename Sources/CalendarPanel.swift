import SwiftUI

/// A month of days. Each day is filled with the colours of whatever was done: one item fills it,
/// several split it into bars or a grid (see `dayGrid`). The chips double as the legend and the filter.
struct CalendarPanel: View {
    @Environment(\.uiScale) private var k
    @ObservedObject var store: TimerStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var browsedMonth: Date?
    @State private var forward = true
    @State private var filter: UUID?
    @State private var openDay: String?

    private var calendar: Calendar { .current }
    private var currentMonth: Date { calendar.dateInterval(of: .month, for: store.todayDate)!.start }
    private var month: Date { browsedMonth ?? currentMonth }

    private struct Item: Identifiable {
        let id: UUID
        let name: String
        let color: Color
        let colorKey: String
        let habit: Habit?
    }

    private var items: [Item] {
        store.sequences.map { Item(id: $0.id, name: $0.name, color: Palette.accent($0.color), colorKey: $0.color, habit: nil) }
            + store.habits.map { Item(id: $0.id, name: $0.name, color: Palette.accent($0.color), colorKey: $0.color, habit: $0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16 * k) {
            header
            FlowLayout(spacing: 6 * k) {
                chip("Everything", color: nil, id: nil)
                ForEach(items) { chip($0.name, color: $0.color, id: $0.id) }
            }
            .motion(.snappy(duration: 0.25), value: filter)
            VStack(spacing: 6 * k) {
                weekdayRow
                grid
                    .id(month)
                    .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                            removal: .opacity))
            }
            .clipped()
            if let summary {
                Text(summary)
                    .font(Typeface.ui(13 * k, .medium))
                    .foregroundStyle(Palette.secondary)
                    .contentTransition(.numericText())
            }
        }
        .padding(20 * k)
        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 22 * k))
        .overlay { RoundedRectangle(cornerRadius: 22 * k).strokeBorder(Palette.line) }
        .motion(.spring(response: 0.42, dampingFraction: 0.88), value: month)
        .onChange(of: currentMonth) { _, currentMonth in
            if browsedMonth == currentMonth { browsedMonth = nil }
        }
    }

    // MARK: Header and filter

    private var header: some View {
        HStack(spacing: 6 * k) {
            Text(month, format: .dateTime.month(.wide).year())
                .font(Typeface.ui(18 * k, .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .contentTransition(.interpolate)
            Spacer()
            if !isCurrentMonth {
                Button("This month") { go(to: currentMonth) }
                    .buttonStyle(HoverButtonStyle(cornerRadius: 7 * k))
                    .font(Typeface.ui(12 * k, .medium))
                    .foregroundStyle(Palette.secondary)
                    .padding(.trailing, 4 * k)
                    .transition(.opacity)
            }
            arrow("chevron.left", label: "Previous month", by: -1)
            arrow("chevron.right", label: "Next month", by: 1)
        }
    }

    private func arrow(_ symbol: String, label: String, by months: Int) -> some View {
        Button { go(to: calendar.date(byAdding: .month, value: months, to: month)!) } label: {
            Image(systemName: symbol)
                .font(.system(size: 12 * k, weight: .semibold))
                .frame(width: 28 * k, height: 28 * k)
                .background(Palette.raised, in: Circle())
        }
        .buttonStyle(HoverButtonStyle(cornerRadius: 14 * k))
        .help(label)
        .accessibilityLabel(label)
    }

    private func go(to target: Date) {
        forward = target > month
        browsedMonth = target == currentMonth ? nil : target
        openDay = nil
    }

    private var isCurrentMonth: Bool { month == currentMonth }

    private func chip(_ title: String, color: Color?, id: UUID?) -> some View {
        let selected = filter == id
        return Button { filter = id } label: {
            HStack(spacing: 6 * k) {
                if let color {
                    Circle().fill(color).frame(width: 9 * k, height: 9 * k)
                }
                Text(title).font(Typeface.ui(12 * k, .medium)).lineLimit(1)
            }
            .padding(.vertical, 6 * k)
            .padding(.horizontal, 10 * k)
            .foregroundStyle(selected ? Palette.base : Palette.ink)
            .background(selected ? Palette.ink : Palette.raised, in: Capsule())
        }
        .buttonStyle(HoverButtonStyle(cornerRadius: 14 * k))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Grid

    private var weekdayRow: some View {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        let ordered = Array(symbols[first...] + symbols[..<first])
        return HStack(spacing: 6 * k) {
            ForEach(Array(ordered.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(Typeface.ui(11 * k, .semibold))
                    .foregroundStyle(Palette.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private var grid: some View {
        let days = calendar.range(of: .day, in: .month, for: month)!.count
        let lead = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6 * k), count: 7), spacing: 6 * k) {
            ForEach(0..<lead, id: \.self) { index in
                Color.clear.aspectRatio(1, contentMode: .fit).id("lead-\(index)")
            }
            ForEach(1...days, id: \.self) { day in
                dayCell(calendar.date(byAdding: .day, value: day - 1, to: month)!, number: day)
            }
        }
    }

    private func done(on key: String) -> [Item] {
        store.log.items(on: key)
            .filter { filter == nil || $0 == filter }
            .compactMap { id in items.first { $0.id == id } }
    }

    private func colors(on key: String) -> [Color] { done(on: key).map(\.color) }

    private func dayCell(_ date: Date, number: Int) -> some View {
        let key = ActivityLog.key(for: date, calendar: calendar)
        let fills = colors(on: key)
        let isToday = key == store.today
        let isFuture = !isToday && date > store.todayDate
        let shape = RoundedRectangle(cornerRadius: 10 * k)
        return Button { openDay = key } label: {
            ZStack(alignment: .topLeading) {
                shape.fill(Palette.ink.opacity(0.05))
                if !fills.isEmpty {
                    DaySplit(colors: fills)
                        .clipShape(shape)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                Text("\(number)")
                    .font(Typeface.ui(11 * k, isToday ? .bold : .semibold))
                    // The number sits on the first colour, so it takes that colour's contrasting ink.
                    .foregroundStyle(done(on: key).first.map { Palette.onAccent($0.colorKey) } ?? Palette.secondary)
                    .padding(6 * k)
            }
            .aspectRatio(1, contentMode: .fit)
            .overlay { if isToday { shape.strokeBorder(Palette.ink, lineWidth: 2) } }
            .opacity(isFuture ? 0.35 : 1)
            .motion(.spring(response: 0.4, dampingFraction: 0.75), value: fills.count)
        }
        .buttonStyle(HoverButtonStyle(cornerRadius: 10 * k))
        .disabled(isFuture)
        .accessibilityLabel(dayLabel(date, key: key))
        .popover(isPresented: Binding(get: { openDay == key }, set: { if !$0 { openDay = nil } }), arrowEdge: .bottom) {
            DayDetail(store: store, date: date, key: key)
        }
    }

    private func dayLabel(_ date: Date, key: String) -> String {
        let names = store.log.items(on: key).compactMap { id in items.first { $0.id == id }?.name }
        let day = date.formatted(.dateTime.month(.wide).day())
        return names.isEmpty ? "\(day), nothing logged" : "\(day): \(names.joined(separator: ", "))"
    }

    /// How many of the month's days so far have something logged, for the chosen filter.
    /// Past months count all their days; the current month counts up to today; future months say nothing.
    private var summary: String? {
        let monthDays = calendar.range(of: .day, in: .month, for: month)!.count
        let elapsed: Int
        if isCurrentMonth {
            elapsed = calendar.component(.day, from: store.todayDate)
        } else if month > currentMonth {
            return nil
        } else {
            elapsed = monthDays
        }
        let count = (0..<elapsed).filter { offset in
            let date = calendar.date(byAdding: .day, value: offset, to: month)!
            return !colors(on: ActivityLog.key(for: date, calendar: calendar)).isEmpty
        }.count
        let span = isCurrentMonth ? "\(count) of \(elapsed) days so far this month" : "\(count) of \(elapsed) days"
        if let name = filter.flatMap({ id in items.first { $0.id == id }?.name }) {
            return "\(name): done \(span)"
        }
        return "Something done: \(span)"
    }
}

/// Splits a day into bars or a grid of colours, row by row.
private struct DaySplit: View {
    @Environment(\.uiScale) private var k
    let colors: [Color]

    var body: some View {
        let grid = dayGrid(colors.count)
        VStack(spacing: 2 * k) {
            ForEach(0..<grid.rows, id: \.self) { row in
                HStack(spacing: 2 * k) {
                    ForEach(0..<grid.columns, id: \.self) { column in
                        Rectangle().fill(colors[row * grid.columns + column])
                    }
                }
            }
        }
    }
}

/// What happened on one day, with habits you can tick off after the fact.
private struct DayDetail: View {
    @Environment(\.uiScale) private var k
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: TimerStore
    let date: Date
    let key: String

    var body: some View {
        #if os(iOS)
        ScrollView {
            entries
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Done") { dismiss() }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Palette.panel)
        }
        #else
        entries
        #endif
    }

    private var entries: some View {
        let timers = store.sequences.filter { store.isDone($0.id, on: key) }
        return VStack(alignment: .leading, spacing: 12 * k) {
            Text(date, format: .dateTime.weekday(.wide).month(.wide).day())
                .font(Typeface.ui(14 * k, .semibold))
            if !timers.isEmpty {
                VStack(alignment: .leading, spacing: 6 * k) {
                    ForEach(timers) { timer in
                        Label {
                            Text(timer.name)
                        } icon: {
                            Image(systemName: timer.symbol).foregroundStyle(Palette.accent(timer.color))
                        }
                        .font(Typeface.ui(13 * k))
                    }
                }
            }
            if !store.habits.isEmpty {
                if !timers.isEmpty { Divider() }
                VStack(alignment: .leading, spacing: 4 * k) {
                    ForEach(store.habits) { habit in
                        let done = store.isDone(habit.id, on: key)
                        Button { store.toggleHabit(habit, on: key) } label: {
                            HStack(spacing: 8 * k) {
                                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(done ? Palette.accent(habit.color) : Palette.secondary)
                                    .contentTransition(.symbolEffect(.replace))
                                Text(habit.name)
                                Spacer(minLength: 0)
                            }
                            .font(Typeface.ui(13 * k))
                            .padding(.vertical, 4 * k)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(done ? "Done" : "Not done")
                    }
                }
            }
            if timers.isEmpty && store.habits.isEmpty {
                Text("Nothing logged.").foregroundStyle(Palette.secondary)
            }
        }
        .padding(16 * k)
        .frame(minWidth: 220 * k, alignment: .leading)
    }
}

/// Lays chips out in rows, wrapping when a row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [(indices: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(indices: [Int], width: CGFloat, height: CGFloat)] = []
        var current: (indices: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width && !current.indices.isEmpty {
                rows.append(current)
                current = ([index], size.width, size.height)
            } else {
                current = (current.indices + [index], needed, max(current.height, size.height))
            }
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
