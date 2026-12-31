import SwiftUI
import SweepCore

/// The last look before deleting: every photo that will go.
struct CleanupView: View {
    @Bindable var model: LibraryModel

    var body: some View {
        let photos = model.photosToDelete
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                Text("Delete \(photos.count) photos?").font(.title2).bold()
                if let size = model.size(of: photos) {
                    Text("This frees about \(size) once Recently Deleted is emptied.")
                }
                Text("Click a photo to keep it after all.")
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                    ForEach(photos) { photo in
                        Button { model.rescue(photo.id) } label: {
                            PhotoImage(source: model.source, id: photo.id, sizes: [300], fill: true)
                                .frame(height: 96)
                                .overlay(alignment: .topTrailing) {
                                    if photo.isFavorite {
                                        Image(systemName: "heart.fill")
                                            .foregroundStyle(.white).shadow(radius: 2).padding(6)
                                    }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Keep this photo")
                    }
                }
                .padding(.horizontal, 20)
            }
            .disabled(model.isDeleting)
            VStack(alignment: .leading, spacing: 12) {
                if let error = model.cleanupError {
                    Label("Nothing was deleted: \(error)", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
                HStack {
                    Text("""
                        Photos keeps them in Recently Deleted for about 30 days.
                        With iCloud Photos they disappear from all your devices.
                        """)
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Not Now", role: .cancel) { model.showsCleanup = false }
                        .keyboardShortcut(.cancelAction)
                    Button("Delete \(photos.count) Photos", role: .destructive) {
                        Task { await model.cleanUp(photos) }
                    }
                    .disabled(photos.isEmpty)
                }
                .disabled(model.isDeleting)
            }
            .padding(20)
        }
        .frame(width: 720, height: 560)
        .interactiveDismissDisabled(model.isDeleting)
    }
}
