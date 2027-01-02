import AppKit
import SwiftUI
import SweepCore

extension KeyAction {
    var title: LocalizedStringKey {
        switch self {
        case .previousPhoto: "Previous photo"
        case .nextPhoto: "Next photo"
        case .selectPrevious: "Also select the previous photo"
        case .selectNext: "Also select the next photo"
        case .toggle: "Switch keep and delete"
        case .keep: "Keep"
        case .delete: "Delete"
        case .previousStack: "Previous stack"
        case .nextStack: "Next stack"
        case .keepAll: "Keep all photos and confirm the stack"
        case .deleteAll: "Mark all photos to delete and confirm the stack"
        case .skip: "Skip the stack"
        case .confirm: "Confirm the stack"
        case .zoomIn: "Zoom in"
        case .zoomOut: "Zoom out"
        case .wholePhoto: "Show the whole photo"
        }
    }
}

extension Shortcut {
    /// Nil if the key cannot be used: with Command, Control or Option, and Escape, Tab and the like.
    init?(_ event: NSEvent) {
        guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return nil }
        let shift = event.modifierFlags.contains(.shift)
        if let special = Self.codes[event.keyCode] {
            self.init(special, shift: shift)
        } else {
            self.init(typed: event.charactersIgnoringModifiers ?? "", shift: shift)
        }
    }

    private static let codes: [UInt16: Special] = [
        123: .left, 124: .right, 125: .down, 126: .up, 49: .space, 36: .enter, 76: .enter,
        51: .backspace, 117: .forwardDelete, 115: .home, 119: .end, 116: .pageUp, 121: .pageDown,
        122: .f1, 120: .f2, 99: .f3, 118: .f4, 96: .f5, 97: .f6, 98: .f7, 100: .f8, 101: .f9, 109: .f10,
        103: .f11, 111: .f12,
    ]

    var name: String {
        let name = switch special {
        case .left: "←"
        case .right: "→"
        case .up: "↑"
        case .down: "↓"
        case .space: String(localized: "Space")
        case .enter: "↩"
        case .backspace: "⌫"
        case .forwardDelete: "⌦"
        case .home: "↖"
        case .end: "↘"
        case .pageUp: "⇞"
        case .pageDown: "⇟"
        // Also the function keys. "ß" would become two letters.
        default: key.uppercased().count == key.count ? key.uppercased() : key
        }
        return shift ? "⇧ " + name : name
    }
}

extension KeyMap {
    func name(_ action: KeyAction) -> String { self[action]?.name ?? "–" }
}

/// The page of the settings to choose the keys.
struct KeySettings: View {
    @Bindable var model: LibraryModel
    /// The action that waits for its new key.
    @State private var recording: KeyAction?
    @State private var monitor: Any?
    @State private var window = WindowReference()

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Photos") {
                    rows([.previousPhoto, .nextPhoto, .selectPrevious, .selectNext, .toggle, .keep, .delete])
                }
                Section("Stacks") {
                    rows([.previousStack, .nextStack, .keepAll, .deleteAll, .skip, .confirm])
                }
                Section("Zoom") { rows([.zoomIn, .zoomOut, .wholePhoto]) }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Text("Click a key to change it. If another action uses the new key, the two swap.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Reset") {
                    recording = nil
                    model.keys = KeyMap()
                }
                .disabled(model.keys == KeyMap())
            }
            .padding(16)
        }
        .frame(width: 480, height: 560)
        .background(WindowReader(reference: window))
        .onAppear(perform: watchKeys)
        .onDisappear {
            recording = nil
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }

    private func rows(_ actions: [KeyAction]) -> some View {
        ForEach(actions, id: \.self) { action in
            LabeledContent {
                Button { recording = recording == action ? nil : action } label: {
                    Group {
                        if recording == action {
                            Text("Press a key")
                        } else {
                            Text(verbatim: model.keys.name(action))
                        }
                    }
                    .frame(minWidth: 90)
                }
                .tint(recording == action ? .accentColor : nil)
            } label: {
                Text(action.title)
            }
        }
    }

    private func watchKeys() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let action = recording, event.window != nil, event.window === window.window,
                  !event.modifierFlags.contains(.command) else { return event }
            if event.keyCode == 53 { // Escape
                recording = nil
            } else if let shortcut = Shortcut(event) {
                model.keys.set(action, to: shortcut)
                recording = nil
            } else {
                NSSound.beep()
            }
            return nil
        }
    }
}
