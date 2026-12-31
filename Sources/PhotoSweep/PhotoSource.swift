import CoreGraphics
import SweepCore

/// Where photos come from: the Photos library, or generated pictures for the demo.
protocol PhotoSource: Sendable {
    func requestAccess() async -> Bool
    func photos() async -> [Photo]
    /// `maxPixels` is the wanted length of the longer side.
    /// With `download`, a photo that is only in iCloud is loaded from there.
    func image(_ id: String, maxPixels: Int, download: Bool) async -> CGImage?
    /// Bytes that each photo takes, with its edits and the video of a Live Photo. Unknown ones are left out.
    func fileSizes(_ ids: [String]) async -> [String: Int64]
    /// Moves photos to "Recently Deleted". False if the user said no when macOS asked.
    func delete(_ ids: [String]) async throws -> Bool
}
