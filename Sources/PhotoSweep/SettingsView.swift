import AppKit
import SwiftUI

enum Appearance: String, CaseIterable {
    case system, light, dark

    /// Applies to all windows. The system setting is followed when nothing is set.
    @MainActor func apply() {
        NSApp.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

struct SettingsView: View {
    @Bindable var updater: Updater
    @AppStorage("appearance") private var appearance = Appearance.system

    var body: some View {
        Form {
            Picker("Appearance", selection: $appearance) {
                Text("Automatic").tag(Appearance.system)
                Text("Light").tag(Appearance.light)
                Text("Dark").tag(Appearance.dark)
            }
            .pickerStyle(.segmented)
            Toggle("Check for updates once a day", isOn: $updater.isAutomatic)
        }
        // Also here, because the main window may be closed.
        .onChange(of: appearance, initial: true) { appearance.apply() }
        .padding(24)
        .frame(width: 420)
    }
}
