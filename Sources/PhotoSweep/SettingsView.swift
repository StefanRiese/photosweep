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

struct UpdateSchedulePicker: View {
    @Bindable var updater: Updater

    var body: some View {
        Picker("Check for updates", selection: $updater.schedule) {
            Text("At every launch").tag(Updater.Schedule.launch)
            Text("Once a day").tag(Updater.Schedule.daily)
            Text("Never").tag(Updater.Schedule.never)
        }
        .fixedSize()
    }
}

struct SettingsView: View {
    enum Page: String { case general, keys }

    @Bindable var updater: Updater
    let model: LibraryModel
    @AppStorage("settingsPage") private var page = Page.general
    @AppStorage("appearance") private var appearance = Appearance.system

    var body: some View {
        TabView(selection: $page) {
            Tab("General", systemImage: "gearshape", value: Page.general) { general }
            Tab("Keyboard", systemImage: "keyboard", value: Page.keys) { KeySettings(model: model) }
        }
        // Also here, because the main window may be closed.
        .onChange(of: appearance, initial: true) { appearance.apply() }
    }

    private var general: some View {
        Form {
            Picker("Appearance", selection: $appearance) {
                Text("Automatic").tag(Appearance.system)
                Text("Light").tag(Appearance.light)
                Text("Dark").tag(Appearance.dark)
            }
            .pickerStyle(.segmented)
            UpdateSchedulePicker(updater: updater)
        }
        .padding(24)
        .frame(width: 420)
    }
}
