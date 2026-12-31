import AppKit
import SwiftUI
import SweepCore

/// One group: large preview on top, the strip to choose from below.
struct GroupView: View {
    @Bindable var model: LibraryModel
    let group: PhotoGroup

    var body: some View {
        VStack(spacing: 0) {
            Label("Read-only prototype: no photo is deleted, and choices are lost when you quit.",
                  systemImage: "eye")
                .font(.caption)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(.yellow.opacity(0.25))
            preview
            Divider()
            strip
            Divider()
            actions
        }
        .confirmationDialog(
            "Delete all \(group.photos.count) photos of this group?", isPresented: $model.asksToDeleteAll
        ) {
            Button("Mark All for Deletion", role: .destructive) { model.confirm(evenIfNothingIsKept: true) }
        } message: {
            Text("No photo in this group is marked to keep.")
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
                    PhotoImage(source: model.source, id: photo.id, sizes: [400, 2400], download: true)
                    HStack(spacing: 6) {
                        badge(photo)
                        Text(photo.date, format: .dateTime.day().month().hour().minute().second())
                        Text("\(photo.width) × \(photo.height)").foregroundStyle(.secondary)
                    }
                    .font(.caption)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    // MARK: Strip

    private var strip: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(group.photos) { photo in
                        thumbnail(photo).id(photo.id)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .frame(height: 150)
            .onChange(of: model.focused, initial: true) { _, id in
                if let id { withAnimation(.easeOut(duration: 0.15)) { scroll.scrollTo(id) } }
            }
        }
    }

    private func thumbnail(_ photo: Photo) -> some View {
        let deleted = model.review.mark(photo.id) == .delete
        let selected = model.selection.contains(photo.id)
        return VStack(spacing: 4) {
            PhotoImage(source: model.source, id: photo.id, sizes: [300], fill: true)
                .frame(width: 130, height: 104)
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
                Image(systemName: "star.fill").foregroundStyle(.yellow).help("Suggested as the best shot")
            }
        }
        .font(.caption)
        .foregroundStyle(.white)
        .shadow(color: .black, radius: 2)
    }

    // MARK: Actions

    private var actions: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Group \(model.groupNumber ?? 0) of \(model.review.groups.count) · "
                     + "keep \(model.review.count(.keep, in: group)), "
                     + "delete \(model.review.count(.delete, in: group))")
                Text("← → move · Space switch · K keep · X delete · S skip · ↩ confirm")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Menu("Group") {
                Button("Split Before Selected Photo") { model.splitAtFocus() }
                    .disabled(model.focused == group.photos[0].id)
                Button("Merge With Next Group") { model.mergeWithNext() }
                    .disabled(model.groupNumber == model.review.groups.count)
            }
            .fixedSize()
            Button("Keep All") { model.markAll(.keep) }
            Button("Delete All") { model.markAll(.delete) }
            Button("Skip") { model.skip() }
            Button("Confirm") { model.confirm() }
                .buttonStyle(.borderedProminent)
        }
        .padding(12)
    }
}
