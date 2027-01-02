import SwiftUI

/// Loads a photo in the given sizes, one after the other, so that a small version shows up at once.
struct PhotoImage: View {
    let source: ImageSource
    let id: String
    let sizes: [Int]
    var fill = false
    /// Load the last size from iCloud if it is not on this Mac.
    var download = false

    @State private var image: CGImage?
    @State private var failed = false
    @State private var shownID: String?

    private struct Request: Equatable {
        let id: String
        let sizes: [Int]
    }

    var body: some View {
        // The color sets the size, so a photo that fills the frame does not push it apart.
        Color.clear
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: fill ? .fill : .fit)
                } else if failed {
                    Image(systemName: "icloud.slash").foregroundStyle(.secondary)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .clipped()
            .task(id: Request(id: id, sizes: sizes)) {
                if shownID != id {
                    image = nil
                    shownID = id
                }
                failed = false
                for size in sizes {
                    let loaded = await source.image(
                        id, maxPixels: size, download: download && size == sizes.last)
                    if Task.isCancelled { return }
                    // Another size of the same photo may only make it sharper.
                    if let loaded, loaded.width > image?.width ?? 0 { image = loaded }
                }
                failed = image == nil
            }
    }
}
