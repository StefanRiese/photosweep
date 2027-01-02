import SwiftUI
import SweepCore

/// Filter, grouping, and the rest that is not needed all the time.
struct MainToolbar: ToolbarContent {
    @Bindable var model: LibraryModel
    @State private var showsFilter = false
    @State private var showsGrouping = false
    @State private var showsKeys = false
    @AppStorage("settingsPage") private var settingsPage = SettingsView.Page.general
    @Environment(\.openSettings) private var openSettings

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { showsFilter.toggle() } label: {
                Label("Filter", systemImage: model.filter.isNarrowed
                      ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
            }
            .help("Filter and sort")
            .popover(isPresented: $showsFilter, arrowEdge: .bottom) { filter }

            Button { showsGrouping.toggle() } label: { Label("Grouping", systemImage: "slider.horizontal.3") }
                .help("What counts as a sequence")
                .popover(isPresented: $showsGrouping, arrowEdge: .bottom) { grouping }

            Button { model.startScan() } label: { Label("Rescan", systemImage: "arrow.clockwise") }
                .help("Look for new photos")

            Button { showsKeys.toggle() } label: { Label("Keyboard", systemImage: "keyboard") }
                .help("Keyboard shortcuts")
                .popover(isPresented: $showsKeys, arrowEdge: .bottom) { keys }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Finish…") { model.openCleanup() }
                .disabled(model.review.confirmedDeletions.isEmpty)
                .help("Review and delete the marked photos of all confirmed stacks")
        }
    }

    private var filter: some View {
        Form {
            if model.filter.category == .sequences {
                LabeledContent("At least") {
                    HStack(spacing: 4) {
                        TextField("Photos", value: minPhotos, format: .number)
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 48)
                        Stepper("Photos", value: minPhotos, in: GroupFilter.smallestGroup...999).labelsHidden()
                        Text("photos")
                    }
                }
                Picker("Suggestion", selection: $model.filter.certainty) {
                    Text("All").tag(GroupFilter.Certainty.all)
                    Text("Clear case").tag(GroupFilter.Certainty.clear)
                    Text("Close call").tag(GroupFilter.Certainty.close)
                }
            } else {
                Picker("Kind", selection: $model.filter.topic) {
                    Text("All").tag(Topic?.none)
                    ForEach(Topic.allCases, id: \.self) { Text($0.title).tag(Topic?.some($0)) }
                }
            }
            Picker("Year", selection: $model.filter.year) {
                Text("All").tag(Int?.none)
                ForEach(GroupFilter.years(in: model.review), id: \.self) { Text(String($0)).tag(Int?.some($0)) }
            }
            Picker("Sort by", selection: $model.filter.order) {
                Text("Newest first").tag(GroupFilter.Order.newest)
                Text("Oldest first").tag(GroupFilter.Order.oldest)
                Text("Most photos").tag(GroupFilter.Order.mostPhotos)
            }
            Button("Reset") { model.filter.reset() }
        }
        .padding(16)
        .frame(width: 280)
    }

    private var minPhotos: Binding<Int> {
        Binding(get: { model.filter.minPhotos },
                set: { model.filter.minPhotos = min(max($0, GroupFilter.smallestGroup), 999) })
    }

    private func setting(_ key: WritableKeyPath<GroupingSettings, Bool>) -> Binding<Bool> {
        Binding(get: { model.settings[keyPath: key] },
                set: { model.settings[keyPath: key] = $0; model.settingsChanged() })
    }

    private var grouping: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Longest pause between photos: \(Int(model.settings.maxGap)) s")
            Slider(value: $model.settings.maxGap, in: 5...300) { editing in
                if !editing { model.settingsChanged() }
            }
            Text("Difference allowed: \(model.settings.maxDistance, format: .number.precision(.fractionLength(2)))")
                .padding(.top, 6)
            Slider(value: $model.settings.maxDistance, in: 0.1...1.2) {
                EmptyView()
            } minimumValueLabel: {
                Text("Same").font(.caption)
            } maximumValueLabel: {
                Text("Loose").font(.caption)
            } onEditingChanged: { editing in
                if !editing { model.settingsChanged() }
            }
            Divider().padding(.vertical, 4)
            Toggle(isOn: setting(\.suggestsVariety)) {
                Text("Suggest several shots if they are clearly different")
                    .fixedSize(horizontal: false, vertical: true)
            }
            Toggle("Look for receipts and documents", isOn: setting(\.findsDocuments))
            Divider().padding(.vertical, 4)
            Button("Analyze Everything Again") {
                showsGrouping = false
                model.analyzeAgain()
            }
        }
        .monospacedDigit()
        .padding(16)
        .frame(width: 320)
    }

    private static let shortcuts: [(actions: [KeyAction], text: LocalizedStringKey)] = [
        ([.previousPhoto, .nextPhoto], "Previous or next photo"),
        ([.selectPrevious, .selectNext], "Select several to compare"),
        ([.previousStack, .nextStack], "Previous or next stack"), ([.toggle], KeyAction.toggle.title),
        ([.keep], KeyAction.keep.title), ([.delete], KeyAction.delete.title),
        ([.keepAll], KeyAction.keepAll.title), ([.deleteAll], KeyAction.deleteAll.title),
        ([.skip], KeyAction.skip.title), ([.confirm], KeyAction.confirm.title),
        ([.zoomIn, .zoomOut], "Zoom in and out"), ([.wholePhoto], KeyAction.wholePhoto.title),
    ]

    private var keys: some View {
        VStack(alignment: .leading, spacing: 12) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                ForEach(Self.shortcuts.indices, id: \.self) { i in
                    GridRow {
                        Text(verbatim: Self.shortcuts[i].actions.map(model.keys.name).joined(separator: "  ")).bold()
                        Text(Self.shortcuts[i].text).foregroundStyle(.secondary)
                    }
                }
            }
            Button("Change Keys…") {
                showsKeys = false
                settingsPage = .keys
                openSettings()
            }
        }
        .padding(16)
    }
}
