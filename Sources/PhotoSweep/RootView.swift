import AppKit
import SwiftUI
import SweepCore

struct RootView: View {
    @Bindable var model: LibraryModel
    @State private var keyMonitor: Any?

    var body: some View {
        Group {
            switch model.phase {
            case .welcome: welcome
            case .denied: denied
            case .loading: ProgressView("Reading the photo library…")
            case .analyzing(let done, let total): progress(done, total)
            case .ready: main
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear(perform: watchKeys)
        .onDisappear {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
        }
    }

    private var welcome: some View {
        ContentUnavailableView {
            Label("Photo Sweep", systemImage: "photo.stack")
        } description: {
            Text("Finds photo sequences and lets you choose which shots to keep.\n"
                 + "This prototype only reads. It cannot change or delete a photo.")
        } actions: {
            Button("Scan Photos Library") { model.startScan() }
                .buttonStyle(.borderedProminent)
        }
    }

    private var denied: some View {
        ContentUnavailableView {
            Label("No access to Photos", systemImage: "lock")
        } description: {
            Text("Allow Photo Sweep under System Settings › Privacy & Security › Photos, then try again.")
        } actions: {
            Button("Open System Settings") {
                NSWorkspace.shared.open(
                    URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")!)
            }
            Button("Try Again") { model.startScan() }
        }
    }

    private func progress(_ done: Int, _ total: Int) -> some View {
        VStack(spacing: 12) {
            ProgressView(value: Double(done), total: Double(max(total, 1))) {
                Text("Comparing photos")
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
                .navigationSplitViewColumnWidth(min: 230, ideal: 260, max: 360)
        } detail: {
            if let group = model.group {
                GroupView(model: model, group: group)
            } else {
                ContentUnavailableView(
                    "No sequences found", systemImage: "photo.stack",
                    description: Text("Allow longer pauses or less similar photos in the sidebar."))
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
        guard model.phase == .ready, !model.asksToDeleteAll, event.window?.attachedSheet == nil,
              event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return false }
        let shift = event.modifierFlags.contains(.shift)
        switch event.keyCode {
        case 123: model.moveFocus(by: -1, extend: shift)
        case 124: model.moveFocus(by: 1, extend: shift)
        case 125: model.moveGroup(by: 1)
        case 126: model.moveGroup(by: -1)
        case 36, 76: model.confirm()
        case 49: model.toggleSelection()
        default:
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "k": model.markSelection(.keep)
            case "x": model.markSelection(.delete)
            case "s": model.skip()
            default: return false
            }
        }
        return true
    }
}
