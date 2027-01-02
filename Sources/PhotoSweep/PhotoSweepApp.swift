import AppKit
import SwiftUI
import SweepCore

@main
struct PhotoSweepApp: App {
    @State private var model: LibraryModel
    @State private var importer: ImportModel
    @State private var updater = Updater()

    init() {
        let demo = CommandLine.arguments.contains("--demo")
        let source: PhotoSource = demo ? DemoLibrary() : PhotosLibrary()
        let store = demo ? nil : Store(
            folder: .applicationSupportDirectory.appending(path: "Photo Sweep"), version: Analyzer.version)
        let model = LibraryModel(source: source, store: store, defaults: demo ? nil : .standard)
        if demo || model.hasSavedScan { model.startScan() }
        _model = State(initialValue: model)
        _importer = State(initialValue: ImportModel(source: source, store: store))
    }

    var body: some Scene {
        Window("Photo Sweep", id: "main") {
            RootView(model: model, importer: importer, updater: updater)
                .task { await updater.checkInBackground() }
                .frame(minWidth: 900, minHeight: 600)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    model.saveChoices()
                }
        }
        .defaultSize(width: 1280, height: 820)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { Task { await updater.checkNow() } }
            }
        }
        Settings { SettingsView(updater: updater, model: model) }
    }
}
