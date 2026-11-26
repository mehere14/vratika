import AppKit
import SwiftUI

@main
struct NamedTimersApp: App {
    @StateObject private var store = TimerStore()
    @StateObject private var windows = WindowController()
    @State private var editRequest = false

    var body: some Scene {
        Window("Vratika", id: "main") {
            TimerDashboard(store: store, editRequest: $editRequest)
                .frame(minWidth: 840, minHeight: 620)
                .background(WindowAttachment { windows.attach($0, launchMode: store.launchMode) })
        }
        .defaultSize(width: 1120, height: 760)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .help) {
                Button("Vratika Support") { openHelp("support") }
                Button("Privacy Policy") { openHelp("privacy") }
                Button("Terms of Use") { openHelp("terms") }
            }
            CommandGroup(replacing: .newItem) {
                Button("New Timer") { editRequest = true }
                    .keyboardShortcut("n")
            }
            CommandMenu("Timer") {
                Button(store.status == .running ? "Pause" : "Start or Resume") { store.toggle() }
                    .keyboardShortcut(" ", modifiers: [.option])
                    .disabled(store.selected == nil)
                Button("Next Step") { store.skip() }
                    .keyboardShortcut(.rightArrow, modifiers: [.option])
                    .disabled(!store.isActive)
                Button("Reset Timer") { store.reset() }
                    .keyboardShortcut("r")
                    .disabled(store.status == .ready)
                Divider()
                Toggle("Sound Cues", isOn: $store.sounds)
                Picker("Open App In", selection: $store.launchMode) {
                    ForEach(LaunchMode.allCases) { mode in Text(mode.rawValue).tag(mode) }
                }
            }
        }
    }

    private func openHelp(_ section: String) {
        guard let url = URL(string: "https://www.coralworks.ca/vratika#\(section)") else { return }
        NSWorkspace.shared.open(url)
    }
}

@MainActor
final class WindowController: ObservableObject {
    weak var window: NSWindow?
    private var appliedLaunchMode = false

    func attach(_ window: NSWindow, launchMode: LaunchMode) {
        self.window = window
        window.title = "Vratika"
        window.isRestorable = false
        guard !appliedLaunchMode else { return }
        appliedLaunchMode = true
        DispatchQueue.main.async {
            switch launchMode {
            case .fullscreen:
                if !window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
            case .minimized:
                window.miniaturize(nil)
            case .windowed:
                break
            }
        }
    }
}

struct WindowAttachment: NSViewRepresentable {
    let attach: (NSWindow) -> Void

    func makeNSView(context: Context) -> Bridge {
        let view = Bridge()
        view.attach = attach
        return view
    }

    func updateNSView(_ view: Bridge, context: Context) { view.attach = attach }

    final class Bridge: NSView {
        var attach: ((NSWindow) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { attach?(window) }
        }
    }
}
