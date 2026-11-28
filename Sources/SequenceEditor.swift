import SwiftUI

struct SequenceEditor: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var titleFocused: Bool
    @State private var draft: TimerSequence
    @State private var steps: [StepInput]
    @State private var rounds: String
    @State private var duration: String
    let onSave: (TimerSequence) -> Void
    private let isNew: Bool

    init(sequence: TimerSequence, onSave: @escaping (TimerSequence) -> Void) {
        _draft = State(initialValue: sequence)
        _steps = State(initialValue: (sequence.steps.isEmpty ? TimerSequence.blank().steps : sequence.steps).map(StepInput.init))
        _rounds = State(initialValue: String(sequence.rounds))
        _duration = State(initialValue: String(sequence.breathingMinutes))
        self.onSave = onSave
        isNew = sequence.name.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(isNew ? "New timer" : "Edit timer")
                .font(Typeface.display(30))
                .padding(.bottom, 19)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 7) {
                        fieldLabel("Name")
                        TextField("e.g. Morning stretch", text: $draft.name)
                            .font(.system(size: 13))
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Name")
                            .focused($titleFocused)
                    }

                    Picker("Timer type", selection: $draft.kind) {
                        ForEach(SequenceKind.allCases) { kind in Text(kind.title).tag(kind) }
                    }
                    .pickerStyle(.segmented)

                    Group {
                        if draft.kind == .intervals { intervalFields } else { breathingFields }
                    }
                    .transition(.opacity.combined(with: .offset(y: 6)))

                    EditorColorPicker(key: $draft.color)
                }
                // Room inside the scroll view's clip for the 3-point focus ring around text fields.
                .padding(.horizontal, 5)
                .padding(.top, 4)
                .padding(.bottom, 9)
                .motion(.snappy(duration: 0.3), value: draft.kind)
            }
            .padding(.horizontal, -5)
            .frame(maxHeight: .infinity)
            #if os(iOS)
            .scrollDismissesKeyboard(.interactively)
            #endif

            Divider()
            HStack(spacing: 10) {
                if let result {
                    Text("\(durationLabel(result.totalSeconds)) total")
                        .font(Typeface.ui(12))
                        .foregroundStyle(Palette.secondary)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save timer") {
                    guard let result else { return }
                    onSave(result)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(result == nil)
            }
            .padding(.top, 14)
            #if os(iOS)
            .buttonStyle(.bordered)
            .controlSize(.large)
            #endif
        }
        #if os(macOS)
        .padding(23)
        .frame(width: 510, height: 500)
        #else
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #endif
        .background { Palette.sidebar.ignoresSafeArea() }
        .foregroundStyle(Palette.ink)
        .font(Typeface.ui(13))
        .tint(Palette.accent(draft.color))
        #if os(macOS)
        .onAppear { titleFocused = true }
        #endif
    }

    private var intervalFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            #if os(macOS)
            HStack {
                fieldLabel("Steps")
                Spacer()
                fieldLabel("Min").frame(width: 42)
                fieldLabel("Sec").frame(width: 42)
                Color.clear.frame(width: 68, height: 1)
            }
            #else
            fieldLabel("Steps")
            #endif
            ForEach($steps) { $step in
                #if os(macOS)
                HStack(spacing: 6) {
                    stepName($step.name)
                    numberField("0", value: $step.minutes, width: 42, label: "Minutes")
                    numberField("00", value: $step.seconds, width: 42, label: "Seconds")
                    stepActions(step.id)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
                #else
                VStack(alignment: .leading, spacing: 4) {
                    stepName($step.name)
                    HStack(spacing: 6) {
                        VStack(spacing: 4) {
                            fieldLabel("Min")
                            numberField("0", value: $step.minutes, width: 44, label: "Minutes")
                        }
                        VStack(spacing: 4) {
                            fieldLabel("Sec")
                            numberField("00", value: $step.seconds, width: 44, label: "Seconds")
                        }
                        Spacer(minLength: 0)
                        stepActions(step.id)
                    }
                }
                .padding(10)
                .background(Palette.panel, in: RoundedRectangle(cornerRadius: 12))
                #endif
            }

            HStack {
                Button { steps.append(StepInput(.init(name: "", seconds: 60))) } label: {
                    Label("Add step", systemImage: "plus")
                }
                .disabled(steps.count >= 50)
                Spacer()
                fieldLabel("Rounds")
                numberField("1", value: $rounds, width: 45, label: "Rounds")
            }
            if !validIntervals {
                Text("Give each step a name and duration. Enter 0–999 minutes, 0–59 seconds and 1–99 rounds.")
                    .font(Typeface.ui(11))
                    .foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .motion(.snappy(duration: 0.28), value: steps.map(\.id))
    }

    private var breathingFields: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                fieldLabel("Session length")
                Spacer()
                numberField("15", value: $duration, width: 48, label: "Session length in minutes")
                Text("min").foregroundStyle(Palette.secondary)
            }
            phaseStepper("Inhale", value: $draft.inhaleSeconds)
            phaseStepper("Hum out", value: $draft.exhaleSeconds)
            Text(validDuration
                 ? "About \(String(format: "%g", (draft.breathsPerMinute * 10).rounded() / 10)) breaths a minute. 4 s in and 8 s out is a calm default."
                 : "Enter a session length of 1–240 minutes.")
                .font(Typeface.ui(12))
                .foregroundStyle(Palette.secondary)
        }
    }

    private func phaseStepper(_ title: String, value: Binding<Int>) -> some View {
        HStack {
            fieldLabel(title)
            Spacer()
            Text("\(value.wrappedValue) s")
                .font(Typeface.ui(13)).monospacedDigit()
                .monospacedDigit()
                .frame(width: 44, alignment: .trailing)
            Stepper(title, value: value, in: TimerSequence.breathPhaseRange)
                .labelsHidden()
        }
        .accessibilityElement(children: .combine)
    }

    private func stepName(_ name: Binding<String>) -> some View {
        TextField("Step name", text: name)
            .font(.system(size: 13))
            .textFieldStyle(.roundedBorder)
            .accessibilityLabel("Step name")
    }

    private func numberField(_ placeholder: String, value: Binding<String>, width: CGFloat, label: String) -> some View {
        TextField(placeholder, text: value)
            .font(.system(size: 13))
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.center)
            .frame(width: width)
            .accessibilityLabel(label)
            #if os(iOS)
            .keyboardType(.numberPad)
            #endif
    }

    @ViewBuilder
    private func stepActions(_ id: UUID) -> some View {
        rowButton("Move up", symbol: "chevron.up", isEnabled: id != steps.first?.id) {
            guard let index = steps.firstIndex(where: { $0.id == id }), index > 0 else { return }
            steps.swapAt(index, index - 1)
        }
        rowButton("Move down", symbol: "chevron.down", isEnabled: id != steps.last?.id) {
            guard let index = steps.firstIndex(where: { $0.id == id }), index + 1 < steps.count else { return }
            steps.swapAt(index, index + 1)
        }
        rowButton("Remove step", symbol: "minus.circle", isEnabled: steps.count > 1) {
            steps.removeAll { $0.id == id }
        }
    }

    private func rowButton(_ label: String, symbol: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                #if os(macOS)
                .frame(width: 17, height: 21)
                #else
                .frame(width: 44, height: 44)
                #endif
        }
        .buttonStyle(HoverButtonStyle(cornerRadius: 4))
        .help(label)
        .accessibilityLabel(label)
        .disabled(!isEnabled)
    }

    private func fieldLabel(_ name: String) -> some View {
        Text(name).font(Typeface.ui(12, .medium)).foregroundStyle(Palette.secondary)
    }

    private var validDuration: Bool { (1...240).contains(Int(duration) ?? 0) }
    private var validIntervals: Bool {
        (1...99).contains(Int(rounds) ?? 0) && steps.allSatisfy { $0.value != nil }
    }

    private var result: TimerSequence? {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        var result = draft
        result.name = name
        switch draft.kind {
        case .intervals:
            guard validIntervals, let roundCount = Int(rounds) else { return nil }
            result.steps = steps.compactMap(\.value)
            result.rounds = roundCount
            if result.symbol == "wind" { result.symbol = "timer" }
        case .breathing:
            guard validDuration, let sessionLength = Int(duration) else { return nil }
            result.breathingMinutes = sessionLength
            result.symbol = "wind"
        }
        return result
    }

    private struct StepInput: Identifiable {
        let id: UUID
        var name: String
        var minutes: String
        var seconds: String

        init(_ step: TimerStep) {
            id = step.id
            name = step.name
            minutes = String(step.seconds / 60)
            seconds = String(format: "%02d", step.seconds % 60)
        }

        var value: TimerStep? {
            let text = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty,
                  let wholeMinutes = minutes.isEmpty ? 0 : Int(minutes), (0...999).contains(wholeMinutes),
                  let wholeSeconds = seconds.isEmpty ? 0 : Int(seconds), (0...59).contains(wholeSeconds),
                  wholeMinutes + wholeSeconds > 0 else { return nil }
            return .init(id: id, name: text, seconds: 60 * wholeMinutes + wholeSeconds)
        }
    }
}
