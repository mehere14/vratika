import SwiftUI

// The window shows one of two screens, and each fact appears once on each:
// - Home: today's date, the timers (launch), the habits (tick off for today) and the month calendar.
// - Timer: one timer full-window, with a way back Home. The round, step, time left and timeline live in TimerStage.
struct TimerDashboard: View {
    @ObservedObject var store: TimerStore
    @Binding var editRequest: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingTimer = false
    @State private var editing: EditorItem?
    @State private var pending: PendingAction?
    /// Layout scale: 1 at the default 1240×800 window, growing with the window up to 2× in full screen.
    @State private var k: CGFloat = 1

    #if os(iOS)
    private let phoneLayout = true
    #else
    private let phoneLayout = false
    #endif

    private static func scale(for size: CGSize) -> CGFloat {
        min(2, max(1, min(size.width / 1240, size.height / 800)))
    }

    var body: some View {
        ZStack {
            if showingTimer, let sequence = store.selected {
                timerScreen(sequence)
                    .id(sequence.id)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .move(edge: .trailing).combined(with: .opacity)))
            } else {
                home
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.98)),
                                            removal: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { k = Self.scale(for: proxy.size) }
                    .onChange(of: proxy.size) { _, size in k = Self.scale(for: size) }
            }
        }
        .environment(\.uiScale, k)
        .motion(.spring(response: 0.45, dampingFraction: 0.88), value: showingTimer)
        .background(Palette.base)
        .foregroundStyle(Palette.ink)
        .font(Typeface.ui(13 * k))
        #if os(macOS)
        .focusEffectDisabled()
        #endif
        .onChange(of: editRequest) { _, value in
            if value {
                perform(.editTimer(.blank()))
                editRequest = false
            }
        }
        #if os(iOS)
        .fullScreenCover(item: $editing, content: editor)
        #else
        .sheet(item: $editing, content: editor)
        #endif
        .alert(pending?.title ?? "", isPresented: Binding(
            get: { pending != nil },
            set: { if !$0 { pending = nil } }
        ), presenting: pending) { action in
            Button(action.buttonTitle, role: .destructive) { execute(action) }
            Button("Cancel", role: .cancel) {}
        } message: { action in
            Text(action.message)
        }
    }

    @ViewBuilder
    private func editor(_ item: EditorItem) -> some View {
        switch item {
        case .timer(let sequence): SequenceEditor(sequence: sequence) { store.save($0) }
        case .habit(let habit): HabitEditor(habit: habit) { store.save($0) }
        }
    }

    // MARK: Home

    private var home: some View {
        GeometryReader { proxy in
            let wide = !phoneLayout && proxy.size.width >= 1000 * k
            ScrollView {
                VStack(alignment: .leading, spacing: 28 * k) {
                    homeHeader
                    if wide {
                        HStack(alignment: .top, spacing: 28 * k) {
                            lists.frame(maxWidth: .infinity)
                            CalendarPanel(store: store).frame(width: min(560 * k, proxy.size.width * 0.45))
                        }
                    } else {
                        lists
                        CalendarPanel(store: store)
                    }
                }
                .padding(.horizontal, phoneLayout ? 16 : 36 * k)
                .padding(.top, phoneLayout ? 8 : 44 * k)
                .padding(.bottom, 32 * k)
                .frame(maxWidth: 1500 * k)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
    }

    /// The day is the heading of Home. The name sits above it as a small signature, so the two never compete.
    private var homeHeader: some View {
        VStack(alignment: .leading, spacing: 2 * k) {
            HStack(alignment: .center) {
                HStack(alignment: .firstTextBaseline, spacing: 8 * k) {
                    Text("Vratika")
                        .font(Typeface.wordmark(20 * k))
                        .foregroundStyle(Palette.ink.opacity(0.75))
                    // The name's Sanskrit root, vrata: a vow kept day by day.
                    Text("व्रतिका")
                        .font(Typeface.wordmark(15 * k))
                        .foregroundStyle(Palette.secondary)
                        .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
                Spacer()
                soundToggle
            }
            Text(store.todayDate, format: .dateTime.weekday(.wide).month(.wide).day())
                .font(Typeface.dateline(phoneLayout ? 44 : 58 * k))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
                // Amita's line box is tall for Devanagari marks; tuck the date closer to the name above it.
                .padding(.top, -10 * k)
                .padding(.bottom, -12 * k)
        }
    }

    private var lists: some View {
        VStack(alignment: .leading, spacing: 30 * k) {
            section("Timers", addLabel: "New timer", add: { perform(.editTimer(.blank())) }) {
                ForEach(store.sequences) { timerCard($0) }
            }
            section("Habits", addLabel: "New habit", add: { perform(.editHabit(.blank())) }) {
                ForEach(store.habits) { habitCard($0) }
            }
        }
        .motion(.spring(response: 0.45, dampingFraction: 0.85), value: store.sequences.map(\.id))
        .motion(.spring(response: 0.45, dampingFraction: 0.85), value: store.habits.map(\.id))
    }

    private func section<Content: View>(_ title: String, addLabel: String, add: @escaping () -> Void,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12 * k) {
            HStack {
                Text(title)
                    .font(Typeface.ui(13 * k, .bold))
                    .textCase(.uppercase)
                    .foregroundStyle(Palette.secondary)
                Spacer()
                Button(action: add) {
                    Label(addLabel, systemImage: "plus")
                        .font(Typeface.ui(12 * k, .semibold))
                        .padding(.vertical, 6 * k)
                        .padding(.horizontal, 10 * k)
                        .frame(minHeight: phoneLayout ? 44 : nil)
                }
                .buttonStyle(HoverButtonStyle(cornerRadius: 8 * k))
                .foregroundStyle(Palette.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 270 * k), spacing: 12 * k)], spacing: 12 * k) {
                content()
            }
        }
    }

    private func timerCard(_ sequence: TimerSequence) -> some View {
        let accent = Palette.accent(sequence.color)
        let live = sequence.id == store.selectedID && store.isActive
        return Button { perform(.open(sequence)) } label: {
            HStack(spacing: 12 * k) {
                IconTile(symbol: sequence.symbol, accent: accent, size: 42 * k)
                VStack(alignment: .leading, spacing: 4 * k) {
                    Text(sequence.name)
                        .font(Typeface.ui(14 * k, .semibold))
                        .lineLimit(1)
                    Text(timerStatus(sequence, live: live))
                        .font(Typeface.ui(12 * k, live ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundStyle(live ? accent : Palette.secondary)
                        .contentTransition(.numericText(countsDown: true))
                }
                Spacer(minLength: 4)
                Image(systemName: live ? "arrow.right" : "play.fill")
                    .font(.system(size: 12 * k, weight: .bold))
                    .foregroundStyle(Palette.onAccent(sequence.color))
                    .frame(width: 30 * k, height: 30 * k)
                    .background(accent, in: Circle())
            }
            .padding(14 * k)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.panel, in: RoundedRectangle(cornerRadius: 16 * k))
            .overlay { RoundedRectangle(cornerRadius: 16 * k).strokeBorder(live ? accent.opacity(0.6) : Palette.line) }
        }
        .buttonStyle(HoverButtonStyle(cornerRadius: 16 * k))
        .accessibilityLabel("\(sequence.name), \(timerStatus(sequence, live: live))")
        .accessibilityHint("Opens the timer")
        .contextMenu {
            Button("Edit") { perform(.editTimer(sequence)) }
            Button("Delete", role: .destructive) { perform(.deleteTimer(sequence)) }
        }
    }

    private func timerStatus(_ sequence: TimerSequence, live: Bool) -> String {
        guard live else { return durationLabel(sequence.totalSeconds) }
        let left = max(0, Int(ceil(Double(sequence.totalSeconds) - store.elapsed)))
        return store.status == .paused ? "Paused · \(clockString(left)) to go" : "Running · \(clockString(left)) to go"
    }

    /// A habit card is its own checkbox: tapping inverts it into the habit's colour for today.
    private func habitCard(_ habit: Habit) -> some View {
        let accent = Palette.accent(habit.color)
        let done = store.isDone(habit.id)
        return Button { store.toggleHabit(habit) } label: {
            HStack(spacing: 12 * k) {
                Image(systemName: done ? "checkmark" : habit.symbol)
                    .font(.system(size: 17 * k, weight: done ? .bold : .medium))
                    .foregroundStyle(done ? accent : accent)
                    .frame(width: 42 * k, height: 42 * k)
                    .background(done ? Palette.onAccent(habit.color) : accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12 * k))
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 4 * k) {
                    Text(habit.name)
                        .font(Typeface.ui(14 * k, .semibold))
                        .lineLimit(1)
                    Text(done ? "Done today" : "Not yet today")
                        .font(Typeface.ui(12 * k))
                        .foregroundStyle(done ? Palette.onAccent(habit.color).opacity(0.75) : Palette.secondary)
                }
                .foregroundStyle(done ? Palette.onAccent(habit.color) : Palette.ink)
                Spacer(minLength: 0)
            }
            .padding(14 * k)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(done ? accent : Palette.panel, in: RoundedRectangle(cornerRadius: 16 * k))
            .overlay { RoundedRectangle(cornerRadius: 16 * k).strokeBorder(done ? .clear : Palette.line) }
            .scaleEffect(done && !reduceMotion ? 1.0 : 0.995)
        }
        .buttonStyle(HoverButtonStyle(cornerRadius: 16 * k))
        .motion(.spring(response: 0.35, dampingFraction: 0.7), value: done)
        .accessibilityLabel(habit.name)
        .accessibilityValue(done ? "Done today" : "Not done today")
        .accessibilityAddTraits(done ? .isSelected : [])
        .contextMenu {
            Button("Edit") { perform(.editHabit(habit)) }
            Button("Delete", role: .destructive) { perform(.deleteHabit(habit)) }
        }
    }

    // MARK: Timer screen

    @ViewBuilder
    private func timerScreen(_ sequence: TimerSequence) -> some View {
        if phoneLayout {
            GeometryReader { proxy in
                ScrollView {
                    timerContent(sequence)
                        .frame(height: max(550, proxy.size.height))
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        } else {
            timerContent(sequence)
        }
    }

    private func timerContent(_ sequence: TimerSequence) -> some View {
        VStack(alignment: .leading, spacing: 16 * k) {
            HStack(alignment: .center, spacing: 10 * k) {
                Button { showingTimer = false } label: {
                    Label("Home", systemImage: "chevron.left")
                        .font(Typeface.ui(13 * k, .semibold))
                        .padding(.vertical, 7 * k)
                        .padding(.horizontal, phoneLayout ? 4 : 10 * k)
                        .frame(minHeight: phoneLayout ? 44 : nil)
                }
                .buttonStyle(HoverButtonStyle(cornerRadius: 9 * k))
                .foregroundStyle(Palette.secondary)
                .keyboardShortcut(.cancelAction)
                Text(sequence.name)
                    .font(Typeface.display(phoneLayout ? 19 : 26 * k))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                soundToggle
                Button { perform(.editTimer(sequence)) } label: {
                    Label("Edit", systemImage: "slider.horizontal.3")
                        #if os(iOS)
                        .labelStyle(.iconOnly)
                        #endif
                        .font(Typeface.ui(phoneLayout ? 16 : 12 * k, .medium))
                        .padding(.vertical, 8 * k)
                        .padding(.horizontal, 12 * k)
                        .frame(minWidth: phoneLayout ? 44 : nil, minHeight: phoneLayout ? 44 : nil)
                        .background(Palette.panel, in: RoundedRectangle(cornerRadius: 9 * k))
                        .overlay { RoundedRectangle(cornerRadius: 9 * k).strokeBorder(Palette.line) }
                }
                .buttonStyle(HoverButtonStyle(cornerRadius: 9 * k))
            }
            TimerStage(sequence: sequence, store: store, compact: phoneLayout)
        }
        .padding(.horizontal, phoneLayout ? 12 : 24 * k)
        .padding(.top, phoneLayout ? 4 : 38 * k)
        .padding(.bottom, phoneLayout ? 8 : 24 * k)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // Full screen and minimize live in the system window buttons, and launch mode lives in the Timer menu,
    // so the only on-screen utility is the sound cue toggle.
    private var soundToggle: some View {
        Button { store.sounds.toggle() } label: {
            Image(systemName: store.sounds ? "speaker.wave.2" : "speaker.slash")
                .font(.system(size: 13 * k))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: phoneLayout ? 44 : 33 * k, height: phoneLayout ? 44 : 30 * k)
        }
        .buttonStyle(HoverButtonStyle(cornerRadius: 8 * k))
        .foregroundStyle(Palette.secondary)
        .motion(.snappy(duration: 0.25), value: store.sounds)
        .help(store.sounds ? "Mute sound cues" : "Enable sound cues")
        .accessibilityLabel(store.sounds ? "Mute sound cues" : "Enable sound cues")
    }

    // MARK: Actions

    private enum EditorItem: Identifiable {
        case timer(TimerSequence), habit(Habit)
        var id: UUID {
            switch self {
            case .timer(let sequence): sequence.id
            case .habit(let habit): habit.id
            }
        }
    }

    private enum PendingAction {
        case open(TimerSequence), editTimer(TimerSequence), deleteTimer(TimerSequence)
        case editHabit(Habit), deleteHabit(Habit)

        var title: String {
            switch self {
            case .open: "Switch timers?"
            case .editTimer: "Stop the current timer?"
            case .deleteTimer: "Delete this timer?"
            case .deleteHabit: "Delete this habit?"
            case .editHabit: ""
            }
        }
        var buttonTitle: String {
            switch self {
            case .open: "Switch"
            case .editTimer: "Continue to Editor"
            default: "Delete"
            }
        }
        var message: String {
            switch self {
            case .open: "Opening a different timer resets the one that is running."
            case .editTimer: "Saving changes resets the timer that is running."
            case .deleteTimer(let sequence): "“\(sequence.name)” and its history will be removed."
            case .deleteHabit(let habit): "“\(habit.name)” and its history will be removed."
            case .editHabit: ""
            }
        }
    }

    private func perform(_ action: PendingAction) {
        switch action {
        case .open(let sequence) where sequence.id == store.selectedID:
            showingTimer = true
        case .open, .editTimer:
            if store.isActive { pending = action } else { execute(action) }
        case .editHabit:
            execute(action)
        case .deleteTimer, .deleteHabit:
            pending = action
        }
    }

    private func execute(_ action: PendingAction) {
        switch action {
        case .open(let sequence):
            store.select(sequence)
            showingTimer = true
        case .editTimer(let sequence): editing = .timer(sequence)
        case .editHabit(let habit): editing = .habit(habit)
        case .deleteTimer(let sequence): store.delete(sequence)
        case .deleteHabit(let habit): store.delete(habit)
        }
    }
}
