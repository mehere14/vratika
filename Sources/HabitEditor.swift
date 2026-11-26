import SwiftUI

struct HabitEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Habit
    let onSave: (Habit) -> Void
    private let isNew: Bool

    init(habit: Habit, onSave: @escaping (Habit) -> Void) {
        _draft = State(initialValue: habit)
        self.onSave = onSave
        isNew = habit.name.isEmpty
    }

    private var trimmedName: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(isNew ? "New habit" : "Edit habit")
                .font(Typeface.display(30))
            Text("Something you tick off once a day, like a walk or a supplement.")
                .font(Typeface.ui(12))
                .foregroundStyle(Palette.secondary)
                .padding(.top, -10)

            VStack(alignment: .leading, spacing: 7) {
                label("Name")
                TextField("e.g. Evening walk", text: $draft.name)
                    .font(.system(size: 13))
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Name")
            }

            VStack(alignment: .leading, spacing: 8) {
                label("Icon")
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(34), spacing: 8), count: 9), alignment: .leading, spacing: 8) {
                    ForEach(Habit.symbols, id: \.self) { symbol in
                        let selected = draft.symbol == symbol
                        Button { draft.symbol = symbol } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 14, weight: .medium))
                                .frame(width: 34, height: 34)
                                .foregroundStyle(selected ? Palette.onAccent(draft.color) : Palette.ink)
                                .background(selected ? Palette.accent(draft.color) : Palette.raised,
                                            in: RoundedRectangle(cornerRadius: 9))
                        }
                        .buttonStyle(HoverButtonStyle(cornerRadius: 9))
                        .accessibilityLabel(symbol.replacingOccurrences(of: ".", with: " "))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .motion(.snappy(duration: 0.2), value: draft.symbol)
            }

            VStack(alignment: .leading, spacing: 8) {
                label("Color")
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(31), spacing: 10), count: 8), alignment: .leading, spacing: 10) {
                    ForEach(Palette.choices, id: \.key) { choice in
                        let selected = draft.color == choice.key
                        Button { draft.color = choice.key } label: {
                            Circle()
                                .fill(Palette.accent(choice.key))
                                .frame(width: 25, height: 25)
                                .scaleEffect(selected ? 1.12 : 1)
                                .overlay {
                                    if selected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(Palette.onAccent(choice.key))
                                    }
                                }
                                .padding(2)
                        }
                        .buttonStyle(HoverButtonStyle(cornerRadius: 14))
                        .help(choice.label)
                        .accessibilityLabel(choice.label)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .motion(.spring(response: 0.3, dampingFraction: 0.6), value: draft.color)
                CustomColorWell(key: $draft.color)
            }

            Spacer(minLength: 0)
            Divider()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add habit" : "Save habit") {
                    var result = draft
                    result.name = trimmedName
                    onSave(result)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(trimmedName.isEmpty)
            }
            .controlSize(.large)
        }
        .padding(26)
        .frame(width: 470, height: 560)
        .background(Palette.sidebar)
        .foregroundStyle(Palette.ink)
        .font(Typeface.ui(13))
        .tint(Palette.accent(draft.color))
    }

    private func label(_ text: String) -> some View {
        Text(text).font(Typeface.ui(12, .medium)).foregroundStyle(Palette.secondary)
    }
}
