import SwiftUI

@main
struct PhotoSweepApp: App {
    @State private var model: LibraryModel

    init() {
        let demo = CommandLine.arguments.contains("--demo")
        let model = LibraryModel(source: demo ? DemoLibrary() : PhotosLibrary())
        if demo { model.startScan() }
        _model = State(initialValue: model)
    }

    var body: some Scene {
        Window("Photo Sweep", id: "main") {
            RootView(model: model)
                .frame(minWidth: 900, minHeight: 600)
        }
        .defaultSize(width: 1280, height: 820)
    }
}
