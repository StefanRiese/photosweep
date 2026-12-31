import AppKit
import SwiftUI
import SweepCore

/// One group: large preview on top, the strip to choose from below.
struct GroupView: View {
    @Bindable var model: LibraryModel
    let group: PhotoGroup
    /// Width of the photos in the strip.
    @AppStorage("stripPhotoWidth") private var stripWidth = 130.0

    var body: some View {
        VStack(spacing: 0) {
            preview
            stripControls
            strip
            actions
        }
        .confirmationDialog(
            "Delete all \(group.photos.count) photos of this stack?", isPresented: $model.asksToDeleteAll
        ) {
            Button("Mark All for Deletion", role: .destructive) { model.confirm(evenIfNothingIsKept: true) }
        } message: {
            Text("No photo in this stack is marked to keep.")
        }
    }

    // MARK: Preview

    /// The selected photos, at most four of them. The focused one is always included.
    private var compared: [Photo] {
        let selected = group.photos.filter { model.selection.contains($0.id) }
        guard selected.count > 4, let focus = selected.firstIndex(where: { $0.id == model.focused }) else {
            return Array(selected.prefix(4))
        }
        let start = min(max(focus - 3, 0), selected.count - 4)
        return Array(selected[start..<(start + 4)])
    }

    private var preview: some View {
        HStack(spacing: 8) {
            ForEach(compared) { photo in
                VStack(spacing: 6) {
                    ZoomablePhoto(model: model, photo: photo)
                    HStack(spacing: 6) {
                        badge(photo)
                        Text(photo.date, format: .dateTime.day().month().hour().minute().second())
                        Text("\(photo.width) × \(photo.height)").foregroundStyle(.secondary)
                    }
                    .font(.caption)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) { ZoomControls(model: model).padding(24) }
    }

    // MARK: Strip

    /// For all photos of the stack at once.
    private var stripControls: some View {
        HStack(spacing: 8) {
            Button { model.markAll(.keep) } label: { Label("Keep All", systemImage: "checkmark.circle") }
                .help("Keep all photos of the stack")
                .disabled(model.review.count(.delete, in: group) == 0)
            Button { model.markAll(.delete) } label: { Label("Delete All", systemImage: "xmark.circle") }
                .help("Delete all photos of the stack")
                .disabled(model.review.count(.keep, in: group) == 0)
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "photo").imageScale(.small)
                Slider(value: $stripWidth, in: 80...320) { Text("Photo size") }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 120)
                Image(systemName: "photo").imageScale(.large)
            }
            .foregroundStyle(.secondary)
            .help("Size of the photos in the strip")
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private var strip: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                Group {
                    // A lazy stack guesses its width, which makes scrolling to a photo less exact. Only long strips need one.
                    if group.photos.count > 60 {
                        LazyHStack(spacing: 8) { thumbnails }
                    } else {
                        HStack(spacing: 8) { thumbnails }
                    }
                }
                .padding(.horizontal, 16)
            }
            // If scroll bars are always shown, macOS sometimes draws a broken one here that covers the times.
            .scrollIndicators(.never)
            .frame(height: stripWidth * 0.8 + 48)
            .onChange(of: model.focused) { _, id in
                if let id { withAnimation(.easeOut(duration: 0.15)) { scroll.scrollTo(id) } }
            }
            .task(id: group.id) {
                // The strip needs its size before it can scroll to a photo.
                try? await Task.sleep(for: .milliseconds(50))
                if !Task.isCancelled, let id = model.focused { scroll.scrollTo(id) }
            }
            // A new stack starts with a new scroll view, not with the position of the last one.
            .id(group.id)
        }
    }

    private var thumbnails: some View {
        ForEach(group.photos) { photo in
            thumbnail(photo).id(photo.id)
        }
    }

    private func thumbnail(_ photo: Photo) -> some View {
        let deleted = model.review.mark(photo.id) == .delete
        let selected = model.selection.contains(photo.id)
        return VStack(spacing: 4) {
            PhotoImage(source: model.source, id: photo.id, sizes: stripWidth > 150 ? [300, 800] : [300], fill: true)
                .frame(width: stripWidth, height: stripWidth * 0.8)
                .opacity(deleted ? 0.4 : 1)
                .overlay(alignment: .topLeading) { badge(photo).font(.title2).padding(5) }
                .overlay(alignment: .topTrailing) { symbols(photo).padding(5) }
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 3)
                }
            Text(photo.date, format: .dateTime.hour().minute().second())
                .font(.caption2).monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            let keys = NSEvent.modifierFlags
            if keys.contains(.shift) {
                model.extendSelection(to: photo.id)
            } else if keys.contains(.command) {
                model.addToSelection(photo.id)
            } else {
                model.select(photo.id)
            }
        }
        .accessibilityLabel(Text(photo.date, format: .dateTime.hour().minute().second()))
        .accessibilityValue(deleted ? "Delete" : "Keep")
    }

    /// Shows keep or delete. A click changes it.
    private func badge(_ photo: Photo) -> some View {
        let deleted = model.review.mark(photo.id) == .delete
        return Button { model.toggle(photo.id) } label: {
            Image(systemName: deleted ? "xmark.circle.fill" : "checkmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, deleted ? .red : .green)
        }
        .buttonStyle(.plain)
        .help(deleted ? "Marked to delete" : "Marked to keep")
    }

    private func symbols(_ photo: Photo) -> some View {
        HStack(spacing: 3) {
            if photo.isEdited { Image(systemName: "slider.horizontal.3").help("Edited") }
            if photo.isFavorite { Image(systemName: "heart.fill").help("Favorite") }
            if model.review.isBest(photo.id) {
                Image(systemName: "star.fill").foregroundStyle(.yellow).help("Suggested to keep")
            }
        }
        .font(.caption)
        .foregroundStyle(.white)
        .shadow(color: .black, radius: 2)
    }

    // MARK: Actions

    private var actions: some View {
        HStack(spacing: 14) {
            Label("\(model.review.count(.keep, in: group)) keep", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Label("\(model.review.count(.delete, in: group)) delete", systemImage: "xmark.circle.fill")
                .foregroundStyle(.red)
            if let size = model.size(of: group.photos.filter { model.review.mark($0.id) == .delete }) {
                Text(size).foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Button("Split Before Selected Photo") { model.splitAtFocus() }
                    .disabled(model.focused == group.photos[0].id)
                Button("Merge With Next Stack in Time") { model.mergeWithNext() }
                    .disabled(!model.canMerge)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
            Button("Skip") { model.skip() }.help("S")
            Button("Confirm") { model.confirm() }
                .buttonStyle(.borderedProminent)
                .help("Return")
        }
        .controlSize(.large)
        .monospacedDigit()
        .padding(16)
    }
}
