import CoreText
import SwiftUI
#if os(macOS)
import AppKit
private typealias NativeColor = NSColor
#else
import UIKit
private typealias NativeColor = UIColor
#endif

enum Palette {
    // Neutrals follow the system appearance: warm near-black in Dark Mode, warm paper in Light Mode.
    static let base = adaptive(light: (0.965, 0.955, 0.945), dark: (0.08, 0.07, 0.10))
    static let sidebar = adaptive(light: (0.925, 0.915, 0.905), dark: (0.10, 0.09, 0.12))
    static let panel = adaptive(light: (1, 1, 1), dark: (0.122, 0.108, 0.144))
    static let raised = adaptive(light: (0.94, 0.93, 0.92), dark: (0.15, 0.134, 0.17))
    static let line = adaptive(light: (0, 0, 0), dark: (1, 1, 1), lightAlpha: 0.10, darkAlpha: 0.09)
    static let ink = adaptive(light: (0.11, 0.10, 0.13), dark: (0.98, 0.95, 0.93))
    static let secondary = adaptive(light: (0.42, 0.40, 0.46), dark: (0.69, 0.65, 0.72))

    static let peach = vivid(1, 0.70, 0.52)
    static let mint = vivid(0.59, 0.84, 0.74)
    static let lavender = vivid(0.75, 0.69, 0.97)
    static let sky = vivid(0.58, 0.77, 0.97)
    static let rose = vivid(0.98, 0.62, 0.72)

    private struct AppearanceColor {
        let light: NativeColor
        let dark: NativeColor

        var color: Color {
            #if os(macOS)
            Color(nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            })
            #else
            Color(uiColor: UIColor { traits in traits.userInterfaceStyle == .dark ? dark : light })
            #endif
        }
    }

    private static func srgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, alpha: CGFloat = 1) -> NativeColor {
        #if os(macOS)
        NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
        #else
        UIColor(red: r, green: g, blue: b, alpha: alpha)
        #endif
    }

    static func adaptive(light: (Double, Double, Double), dark: (Double, Double, Double),
                         lightAlpha: Double = 1, darkAlpha: Double = 1) -> Color {
        AppearanceColor(light: srgb(light.0, light.1, light.2, alpha: lightAlpha),
                        dark: srgb(dark.0, dark.1, dark.2, alpha: darkAlpha)).color
    }

    private static func hsb(_ color: NativeColor) -> (hue: CGFloat, saturation: CGFloat, brightness: CGFloat) {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        #if os(macOS)
        color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        #else
        _ = color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        #endif
        return (hue, saturation, brightness)
    }

    /// A preset accent. Dark Mode uses it as given; Light Mode deepens it so text and fills stay readable on white.
    private static func vividColors(_ r: Double, _ g: Double, _ b: Double) -> AppearanceColor {
        let given = srgb(r, g, b)
        let (hue, saturation, brightness) = hsb(given)
        let deep = NativeColor(hue: hue, saturation: min(1, saturation * 1.12 + 0.04), brightness: brightness * 0.84, alpha: 1)
        return AppearanceColor(light: deep, dark: given)
    }

    static func vivid(_ r: Double, _ g: Double, _ b: Double) -> Color { vividColors(r, g, b).color }

    /// Preset colours, in hue order around the wheel. The first five keys are the originals, so saved items keep theirs.
    private static let presets: [(key: String, label: String, colors: AppearanceColor)] = [
        ("coral", "Coral", vividColors(1.00, 0.45, 0.40)),
        ("peach", "Peach", vividColors(1, 0.70, 0.52)),
        ("tangerine", "Tangerine", vividColors(1.00, 0.60, 0.20)),
        ("gold", "Gold", vividColors(0.98, 0.80, 0.27)),
        ("lime", "Lime", vividColors(0.72, 0.90, 0.32)),
        ("emerald", "Emerald", vividColors(0.27, 0.82, 0.53)),
        ("mint", "Mint", vividColors(0.59, 0.84, 0.74)),
        ("teal", "Teal", vividColors(0.20, 0.78, 0.80)),
        ("sky", "Blue", vividColors(0.58, 0.77, 0.97)),
        ("cobalt", "Cobalt", vividColors(0.36, 0.54, 1.00)),
        ("indigo", "Indigo", vividColors(0.52, 0.46, 0.99)),
        ("lavender", "Lavender", vividColors(0.75, 0.69, 0.97)),
        ("violet", "Violet", vividColors(0.74, 0.45, 0.98)),
        ("magenta", "Magenta", vividColors(0.93, 0.40, 0.84)),
        ("rose", "Rose", vividColors(0.98, 0.62, 0.72)),
        ("crimson", "Crimson", vividColors(0.96, 0.33, 0.47))
    ]

    static var choices: [(key: String, label: String)] { presets.map { ($0.key, $0.label) } }

    // MARK: Custom colours

    /// Custom colours are stored as "#RRGGBB" in the same field as preset names.
    static func isCustom(_ key: String) -> Bool { rgb(key) != nil }

    static func rgb(_ key: String) -> (r: CGFloat, g: CGFloat, b: CGFloat)? {
        guard key.hasPrefix("#"), key.count == 7, let value = UInt32(key.dropFirst(), radix: 16) else { return nil }
        return (CGFloat(value >> 16 & 0xFF) / 255, CGFloat(value >> 8 & 0xFF) / 255, CGFloat(value & 0xFF) / 255)
    }

    private static func components(_ color: NativeColor) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        #if os(macOS)
        let c = color.usingColorSpace(.sRGB) ?? .black
        return (c.redComponent, c.greenComponent, c.blueComponent)
        #else
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let values = color.cgColor.converted(to: space, intent: .relativeColorimetric, options: nil)?.components
        guard let values, values.count >= 3 else { return (0, 0, 0) }
        return (values[0], values[1], values[2])
        #endif
    }

    static func hex(_ color: Color) -> String {
        let (r, g, b) = components(NativeColor(color))
        func byte(_ v: CGFloat) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }

    /// The colour exactly as picked, for the colour well.
    static func picked(_ key: String) -> Color {
        if let (r, g, b) = rgb(key) { return Color(red: r, green: g, blue: b) }
        return accent(key)
    }

    private static func luminance(_ color: NativeColor) -> CGFloat {
        let (r, g, b) = components(color)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    /// A custom pick stays true to itself, except at the extremes: black is lifted to a deep charcoal in
    /// Dark Mode and white is toned to a soft grey in Light Mode, so neither vanishes into the background.
    private static func accentColors(_ key: String) -> AppearanceColor {
        guard let (r, g, b) = rgb(key) else {
            return presets.first { $0.key == key }?.colors ?? presets[1].colors
        }
        let given = srgb(r, g, b)
        let (hue, saturation, brightness) = hsb(given)
        let lum = luminance(given)
        let lifted = NativeColor(hue: hue, saturation: saturation, brightness: max(brightness, 0.42), alpha: 1)
        let toned = NativeColor(hue: hue, saturation: saturation, brightness: min(brightness, 0.72), alpha: 1)
        return AppearanceColor(light: lum > 0.8 ? toned : given, dark: lum < 0.16 ? lifted : given)
    }

    static func accent(_ key: String) -> Color { accentColors(key).color }

    /// Text and icons placed on a fill of this colour: dark on light fills, light on dark fills, per appearance.
    static func onAccent(_ key: String) -> Color {
        func ink(for fill: NativeColor) -> NativeColor {
            luminance(fill) > 0.55 ? srgb(0.08, 0.07, 0.10) : srgb(0.99, 0.98, 0.97)
        }
        let fill = accentColors(key)
        return AppearanceColor(light: ink(for: fill.light), dark: ink(for: fill.dark)).color
    }

    /// Colour for each step of a sequence. Step one uses the sequence colour; later steps jump seven places
    /// round the preset wheel, so neighbouring steps always contrast (peach work, blue rest). A custom colour
    /// starts from the preset nearest its hue, or from peach if it is a grey, black or white.
    static func stepColor(_ key: String, step: Int) -> Color {
        if step == 0 { return accent(key) }
        var start = presets.firstIndex { $0.key == key } ?? 1
        if let (r, g, b) = rgb(key) {
            let (hue, saturation, brightness) = hsb(srgb(r, g, b))
            if saturation > 0.15 && brightness > 0.15 {
                start = presets.indices.min { a, b in hueDistance(presets[a].colors.dark, hue) < hueDistance(presets[b].colors.dark, hue) } ?? 1
            }
        }
        return presets[(start + 7 * step) % presets.count].colors.color
    }

    private static func hueDistance(_ color: NativeColor, _ hue: CGFloat) -> CGFloat {
        let d = abs(hsb(color).hue - hue)
        return min(d, 1 - d)
    }
}

struct EditorColorPicker: View {
    @Binding var key: String

    private var columns: [GridItem] {
        #if os(macOS)
        Array(repeating: GridItem(.fixed(31), spacing: 10), count: 8)
        #else
        [GridItem(.adaptive(minimum: 44, maximum: 44), spacing: 6)]
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Color").font(Typeface.ui(12, .medium)).foregroundStyle(Palette.secondary)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                ForEach(Palette.choices, id: \.key) { choice in
                    let selected = key == choice.key
                    Button { key = choice.key } label: {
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
                            #if os(macOS)
                            .padding(2)
                            #else
                            .frame(width: 44, height: 44)
                            #endif
                    }
                    .buttonStyle(HoverButtonStyle(cornerRadius: 14))
                    .help(choice.label)
                    .accessibilityLabel(choice.label)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .motion(.spring(response: 0.3, dampingFraction: 0.6), value: key)
            customColor
        }
    }

    private var customColor: some View {
        HStack(spacing: 10) {
            ColorPicker("Custom colour", selection: Binding(
                get: { Palette.picked(key) },
                set: { key = Palette.hex($0) }
            ), supportsOpacity: false)
            .labelsHidden()
            Text(Palette.isCustom(key) ? "Custom colour \(key)" : "Or pick any colour, including black or white")
                .font(Typeface.ui(12))
                .foregroundStyle(Palette.isCustom(key) ? Palette.ink : Palette.secondary)
            if Palette.isCustom(key) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.accent(key))
            }
        }
    }
}

/// Type for the whole app. Fonts are Google Fonts (SIL Open Font License) bundled in Resources/Fonts.
/// - Instrument Sans: all interface text. It is a variable font from regular (400) to bold (700).
/// - Amita: the Vratika wordmark (bold) and the date heading on Home (regular). A calligraphic Devanagari face with matching Latin, a nod to the Sanskrit root.
/// - The system font, light with monospaced digits: only the large timer numbers, which need a light weight
///   Instrument Sans does not have.
enum Typeface {
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let value: CGFloat
        if weight == .medium { value = 500 }
        else if weight == .semibold { value = 600 }
        else if weight == .bold || weight == .heavy || weight == .black { value = 700 }
        else { value = 400 }
        let descriptor = CTFontDescriptorCreateWithAttributes([
            kCTFontNameAttribute: "InstrumentSans-Regular",
            kCTFontVariationAttribute: [2003265652: value] // 'wght'
        ] as CFDictionary)
        return Font(CTFontCreateWithFontDescriptor(descriptor, size, nil))
    }

    /// Headings use the interface face at semibold, so the app reads as one family.
    static func display(_ size: CGFloat) -> Font { ui(size, .semibold) }

    static func wordmark(_ size: CGFloat) -> Font { .custom("Amita-Bold", size: size) }

    /// Today's date on Home, in Amita's lighter weight so it reads as a heading rather than a logo.
    static func dateline(_ size: CGFloat) -> Font { .custom("Amita-Regular", size: size) }

    static func number(_ size: CGFloat) -> Font { .system(size: size, weight: .light).monospacedDigit() }
}

struct HoverButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        HoverSurface(configuration: configuration, cornerRadius: cornerRadius)
    }

    private struct HoverSurface: View {
        let configuration: ButtonStyle.Configuration
        let cornerRadius: CGFloat
        @State private var hovering = false
        @Environment(\.isEnabled) private var enabled

        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .background(Palette.ink.opacity(hovering && enabled ? 0.07 : 0), in: RoundedRectangle(cornerRadius: cornerRadius))
                .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.32)
                .scaleEffect(configuration.isPressed && enabled && !reduceMotion ? 0.96 : 1)
                .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.15), value: hovering)
                .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.2), value: enabled)
        }
    }
}

struct IconTile: View {
    let symbol: String
    let accent: Color
    var size: CGFloat = 37

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.43, weight: .medium))
            .foregroundStyle(accent)
            .frame(width: size, height: size)
            .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.28))
            .accessibilityHidden(true)
    }
}

/// Applies an animation only when the person has not asked macOS to reduce motion.
struct MotionAnimation<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: Value

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

extension View {
    func motion<Value: Equatable>(_ animation: Animation, value: Value) -> some View {
        modifier(MotionAnimation(animation: animation, value: value))
    }
}

/// How much to enlarge the layout. 1 at the default window size, larger in full screen on big displays.
private struct UIScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }

extension EnvironmentValues {
    var uiScale: CGFloat {
        get { self[UIScaleKey.self] }
        set { self[UIScaleKey.self] = newValue }
    }
}
