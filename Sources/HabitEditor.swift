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
            #if os(iOS)
            ScrollView { fields }
                .scrollDismissesKeyboard(.interactively)
                .frame(maxHeight: .infinity)
            #else
            fields
            Spacer(minLength: 0)
            #endif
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
            #if os(iOS)
            .buttonStyle(.bordered)
            #endif
        }
        #if os(macOS)
        .padding(26)
        .frame(width: 470, height: 560)
        #else
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #endif
        .background { Palette.sidebar.ignoresSafeArea() }
        .foregroundStyle(Palette.ink)
        .font(Typeface.ui(13))
        .tint(Palette.accent(draft.color))
    }

    private var iconColumns: [GridItem] {
        #if os(macOS)
        Array(repeating: GridItem(.fixed(34), spacing: 8), count: 9)
        #else
        [GridItem(.adaptive(minimum: 44, maximum: 44), spacing: 6)]
        #endif
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Something you tick off once a day, like a walk or a supplement.")
                .font(Typeface.ui(12))
                .foregroundStyle(Palette.secondary)
                #if os(macOS)
                .padding(.top, -10)
                #endif

            VStack(alignment: .leading, spacing: 7) {
                label("Name")
                TextField("e.g. Evening walk", text: $draft.name)
                    .font(.system(size: 13))
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Name")
            }

            VStack(alignment: .leading, spacing: 8) {
                label("Icon")
                LazyVGrid(columns: iconColumns, alignment: .leading, spacing: 8) {
                    ForEach(Habit.symbols, id: \.self) { symbol in
                        let selected = draft.symbol == symbol
                        Button { draft.symbol = symbol } label: {
                            Image(systemName: symbol)
                                .font(.system(size: 14, weight: .medium))
                                .frame(width: 34, height: 34)
                                .foregroundStyle(selected ? Palette.onAccent(draft.color) : Palette.ink)
                                .background(selected ? Palette.accent(draft.color) : Palette.raised,
                                            in: RoundedRectangle(cornerRadius: 9))
                                #if os(iOS)
                                .frame(width: 44, height: 44)
                                #endif
                        }
                        .buttonStyle(HoverButtonStyle(cornerRadius: 9))
                        .accessibilityLabel(symbol.replacingOccurrences(of: ".", with: " "))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .motion(.snappy(duration: 0.2), value: draft.symbol)
            }

            EditorColorPicker(key: $draft.color)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(Typeface.ui(12, .medium)).foregroundStyle(Palette.secondary)
    }
}
