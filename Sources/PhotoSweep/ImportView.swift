import AppKit
import QuickLook
import SwiftUI
import SweepCore

/// The import section: choose files, look at what is new, import.
struct ImportView: View {
    let model: ImportModel
    @State private var isTarget = false
    @State private var preview: URL?

    var body: some View {
        Group {
            switch model.phase {
            case .choosing: choosing
            case .denied: PhotosAccessView { model.startOver() }
            case .reading: progress("Reading the files", nil)
            case .learning(let done, let total): progress("Looking through your library", (done, total))
            case .comparing(let done, let total): progress("Comparing with your library", (done, total))
            case .reviewing: reviewing
            case .importing(let done, let total): progress("Importing", (done, total))
            case .finished: finished
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .quickLookPreview($preview)
    }

    // MARK: Choosing

    private var choosing: some View {
        ContentUnavailableView {
            Label("Import photos and videos", systemImage: "square.and.arrow.down.on.square")
        } description: {
            if model.foundNothing {
                Text("No photos or videos were found there.")
            } else {
                Text("Drop files or folders here. What is already in your library is skipped, also in another resolution.")
            }
        } actions: {
            Button("Choose Files or Folders…", action: choose).buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(isTarget ? Color.accentColor : .secondary.opacity(0.3),
                              style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                .padding(24)
        }
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            model.open(urls)
            return true
        } isTargeted: { isTarget = $0 }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image, .movie, .folder]
        if panel.runModal() == .OK { model.open(panel.urls) }
    }

    private func progress(_ title: LocalizedStringKey, _ count: (done: Int, total: Int)?) -> some View {
        VStack(spacing: 12) {
            if let count {
                ProgressView(value: Double(count.done), total: Double(max(count.total, 1))) {
                    Text(title)
                } currentValueLabel: {
                    Text("\(count.done) of \(count.total)")
                }
            } else {
                ProgressView { Text(title) }
            }
            if case .learning = model.phase {
                Text("This takes longer only the first time.").font(.caption).foregroundStyle(.secondary)
            }
            Button("Stop") { model.cancel() }
        }
        .frame(width: 380)
    }

    // MARK: Looking at the result

    private var reviewing: some View {
        let new = model.items.filter { $0.finding == .new }
        let larger = model.items.filter { if case .larger = $0.finding { true } else { false } }
        let known = model.items.filter { if case .inLibrary = $0.finding { true } else { false } }
        let repeated = model.items.filter { if case .repeated = $0.finding { true } else { false } }
        return VStack(spacing: 0) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    section("New", new)
                    section("Larger than in your library", larger)
                    section("Already in your library", known)
                    section("Chosen more than once", repeated)
                }
                .padding(20)
            }
            Divider()
            HStack(spacing: 12) {
                Button("Start Over") { model.startOver() }
                VStack(alignment: .leading, spacing: 2) {
                    if !model.unreadable.isEmpty {
                        Text("Not readable: \(names(model.unreadable))").lineLimit(1)
                    }
                    if model.unknownCount > 0 {
                        Text("\(model.unknownCount) photos could not be compared")
                            .help("No preview of them is on this Mac, usually because they are only in iCloud.")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Import \(model.chosenCount)") { model.importChosen() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.chosenCount == 0)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    private func names(_ urls: [URL]) -> String {
        let names = urls.prefix(3).map(\.lastPathComponent).formatted()
        return urls.count > 3 ? "\(names), …" : names
    }

    @ViewBuilder private func section(_ title: LocalizedStringKey, _ items: [ImportModel.Item]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text(title).font(.headline)
                    Text(items.count, format: .number).foregroundStyle(.secondary)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: items[0].finding == .new ? 140 : 250), spacing: 12)],
                          alignment: .leading, spacing: 12) {
                    ForEach(items) { item in card(item) }
                }
            }
        }
    }

    private func card(_ item: ImportModel.Item) -> some View {
        Button { model.toggle(item.id) } label: {
            HStack(spacing: 4) {
                picture(ImportFiles(), item.id, size: "\(item.file.width) × \(item.file.height)", isVideo: item.file.isVideo)
                    .overlay(alignment: .topLeading) {
                        Image(systemName: item.isChosen ? "checkmark.circle.fill" : "circle")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, item.isChosen ? Color.accentColor : .white)
                            .shadow(radius: 2)
                            .font(.title2)
                            .padding(6)
                    }
                switch item.finding {
                case .new: EmptyView()
                case .larger(let id), .inLibrary(let id):
                    if let photo = model.photo(id) {
                        picture(model.source, id, size: "\(photo.width) × \(photo.height)", isVideo: photo.duration != nil,
                                label: "Library")
                    }
                case .repeated(let id):
                    if let other = model.items.first(where: { $0.id == id })?.file {
                        picture(ImportFiles(), id, size: "\(other.width) × \(other.height)", isVideo: other.isVideo)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.file.url.lastPathComponent)
        .contextMenu {
            Button("Quick Look") { preview = item.file.url }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.file.url]) }
        }
        .accessibilityLabel(item.file.url.lastPathComponent)
        .accessibilityAddTraits(item.isChosen ? .isSelected : [])
    }

    private func picture(
        _ source: ImageSource, _ id: String, size: String, isVideo: Bool, label: LocalizedStringKey? = nil
    ) -> some View {
        VStack(spacing: 4) {
            PhotoImage(source: source, id: id, sizes: [300], fill: true)
                .frame(height: 110)
                .overlay(alignment: .bottomTrailing) {
                    if isVideo {
                        Image(systemName: "video.fill").foregroundStyle(.white).shadow(radius: 2).padding(6)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
            HStack(spacing: 4) {
                if let label { Text(label).bold() }
                Text(verbatim: size)
            }
            .font(.caption2).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
        }
    }

    // MARK: Afterwards

    private var finished: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Label("\(model.importedCount) imported", systemImage: "checkmark.circle").font(.title2).bold()
                if model.deletedCount > 0 { Text("Smaller copies deleted: \(model.deletedCount)").foregroundStyle(.secondary) }
                if !model.failed.isEmpty {
                    Label("Photos did not accept: \(names(model.failed))", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
                if model.replaced.isEmpty {
                    Button("Import More") { model.startOver() }.padding(.top, 12)
                }
            }
            .padding(24)
            if !model.replaced.isEmpty { smallerCopies }
        }
    }

    private var smallerCopies: some View {
        let count = model.replaced.filter(\.isDeleted).count
        return VStack(spacing: 0) {
            Text("Delete the smaller copies from your library?").font(.headline)
            Text("Click a pair to change it. A deleted copy also leaves its albums.")
                .foregroundStyle(.secondary)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 12)], spacing: 12) {
                    ForEach(model.replaced) { pair in
                        Button { model.toggleReplaced(pair.id) } label: {
                            HStack(spacing: 4) {
                                picture(ImportFiles(), pair.file.id, size: "\(pair.file.width) × \(pair.file.height)",
                                        isVideo: pair.file.isVideo)
                                picture(model.source, pair.id, size: "\(pair.photo.width) × \(pair.photo.height)",
                                        isVideo: pair.photo.duration != nil, label: "Library")
                                    .opacity(pair.isDeleted ? 0.4 : 1)
                                    .overlay(alignment: .topLeading) {
                                        Image(systemName: pair.isDeleted ? "xmark.circle.fill" : "checkmark.circle.fill")
                                            .symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, pair.isDeleted ? .red : .green)
                                            .font(.title2)
                                            .padding(6)
                                    }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(pair.isDeleted ? "Delete" : "Keep")
                    }
                }
                .padding(20)
            }
            Divider()
            HStack {
                if let error = model.deleteError {
                    Label("Nothing was deleted: \(error)", systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                }
                Spacer()
                Button("Keep Both") { model.keepSmaller() }
                Button("Delete \(count) Smaller", role: .destructive) { Task { await model.deleteSmaller() } }
                    .disabled(count == 0)
            }
            .disabled(model.isDeleting)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }
}
