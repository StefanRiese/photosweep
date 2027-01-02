import ImageIO
import AppKit
import SwiftUI
import SweepCore

struct RootView: View {
    enum Section { case cleanUp, importing }

    @Bindable var model: LibraryModel
    let importer: ImportModel
    @Bindable var updater: Updater
    @State private var section = Section.cleanUp
    @State private var keyMonitor: Any?
    @State private var window = WindowReference()
    @AppStorage("appearance") private var appearance = Appearance.system

    var body: some View {
        Group {
            switch section {
            case .cleanUp: cleanUp
            case .importing: ImportView(model: importer)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Section", selection: $section) {
                    Text("Clean Up").tag(Section.cleanUp)
                    Text("Import").tag(Section.importing)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            if let release = updater.release {
                ToolbarItem(placement: .primaryAction) {
                    Button("Update") { updater.showsWindow = true }
                        .help("Version \(release.version.description) is available")
                }
            }
        }
        .sheet(isPresented: $updater.showsWindow) {
            UpdateView(updater: updater, beforeQuit: model.saveChoices)
        }
        .background(WindowReader(reference: window))
        .onChange(of: appearance, initial: true) { appearance.apply() }
        .onChange(of: section) {
            // New photos can belong to a stack, and deleted ones are gone.
            if section == .cleanUp, importer.changedLibrary, model.phase == .ready {
                importer.changedLibrary = false
                model.startScan()
            }
        }
        .onAppear(perform: watchKeys)
        .task {
            guard CommandLine.arguments.contains("--shots") else { return }
            section = .importing
            guard !CommandLine.arguments.contains("--empty") else { return }
            let folder = FileManager.default.temporaryDirectory.appending(path: "shots-\(ProcessInfo.processInfo.processIdentifier)")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (n, p) in [(8, 0), (9, 0), (10, 0), (11, 0), (12, 0), (13, 0), (3, 0), (4, 0), (0, 2), (1, 1), (5, 3), (7, 2)].enumerated() {
                guard let image = DemoLibrary.draw(scene: p.0, shot: p.1, width: 1600) else { continue }
                let url = folder.appending(path: String(format: "IMG-20260512-WA%04d.jpg", n))
                let to = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil)!
                CGImageDestinationAddImage(to, image, nil)
                CGImageDestinationFinalize(to)
            }
            importer.open([folder])
            if CommandLine.arguments.contains("--done") {
                await importer.wait(); importer.importChosen()
            }
        }
        .onDisappear {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
        }
    }

    @ViewBuilder private var cleanUp: some View {
        switch model.phase {
        case .welcome: welcome
        case .denied: PhotosAccessView { model.startScan() }
        case .loading: ProgressView("Reading the photo library…")
        case .analyzing(let done, let total): progress(done, total)
        case .ready: main
        }
    }

    private var welcome: some View {
        ContentUnavailableView {
            Label("Photo Sweep", systemImage: "photo.stack")
        } description: {
            Text("""
                Finds photo sequences and lets you choose which shots to keep.
                Nothing is deleted until you click Finish and confirm.
                """)
        } actions: {
            Button("Scan Photos Library") { model.startScan() }
                .buttonStyle(.borderedProminent)
        }
    }

    private func progress(_ done: Int, _ total: Int) -> some View {
        VStack(spacing: 12) {
            ProgressView(value: Double(done), total: Double(max(total, 1))) {
                Text("Analyzing photos")
            } currentValueLabel: {
                Text("\(done) of \(total) · \(model.photoCount) photos in the library")
            }
            Button("Stop and show results") { model.stopScan() }
        }
        .frame(width: 380)
    }

    private var main: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(min: 240, ideal: 270, max: 360)
        } detail: {
            Group {
                if let group = model.group {
                    GroupView(model: model, group: group)
                        .navigationSubtitle(subtitle(group))
                } else {
                    nothingToShow
                }
            }
            .toolbar { MainToolbar(model: model) }
        }
        .sheet(isPresented: $model.showsCleanup) { CleanupView(model: model) }
        .sheet(isPresented: $model.showsClearCases) { ClearCasesView(model: model) }
    }

    private func subtitle(_ group: PhotoGroup) -> Text {
        if let topic = group.topic { return Text(topic.title) }
        return model.review.isClear(group.id) ? Text("Clear case") : Text("Close call")
    }

    private var nothingToShow: some View {
        ContentUnavailableView {
            if model.review.groups.isEmpty {
                Label("No sequences found", systemImage: "photo.stack")
            } else if model.filter.isNarrowed || model.filter.status != .toReview {
                Label("No matching stacks", systemImage: "line.3.horizontal.decrease")
            } else {
                Label("All stacks reviewed", systemImage: "checkmark.circle")
            }
        } description: {
            if model.review.groups.isEmpty {
                Text("Allow longer pauses or more difference under Grouping.")
            } else {
                Text("\(model.review.confirmedDeletions.count) photos are marked to delete.")
            }
        } actions: {
            if model.filter.isNarrowed {
                Button("Reset Filter") { model.filter.reset() }
            }
        }
    }

    // MARK: Keyboard

    /// Watches keys for the whole window, so they work no matter which part has the focus.
    private func watchKeys() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handle(event) ? nil : event
        }
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard section == .cleanUp, model.phase == .ready, !model.asksToDeleteAll,
              event.window != nil, event.window === window.window, event.window?.attachedSheet == nil,
              let shortcut = Shortcut(event), let action = model.keys.action(for: shortcut) else { return false }
        model.perform(action, isRepeat: event.isARepeat)
        return true
    }
}

/// Shown when macOS does not let the app read the library.
struct PhotosAccessView: View {
    let tryAgain: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("No access to Photos", systemImage: "lock")
        } description: {
            Text("Allow Photo Sweep under System Settings › Privacy & Security › Photos, then try again.")
        } actions: {
            Button("Open System Settings") {
                NSWorkspace.shared.open(
                    URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")!)
            }
            Button("Try Again", action: tryAgain)
        }
    }
}

/// Knows the window of a view, to tell its keys from those of other windows.
final class WindowReference {
    weak var window: NSWindow?
}

struct WindowReader: NSViewRepresentable {
    let reference: WindowReference

    final class View: NSView {
        var reference: WindowReference?
        override func viewDidMoveToWindow() { reference?.window = window }
    }

    func makeNSView(context: Context) -> View {
        let view = View()
        view.reference = reference
        return view
    }

    func updateNSView(_ view: View, context: Context) {}
}
