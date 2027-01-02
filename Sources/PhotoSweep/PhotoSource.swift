import CoreGraphics
import SweepCore

/// Where photos come from: the Photos library, or generated pictures for the demo.
protocol PhotoSource: ImageSource {
    func requestAccess() async -> Bool
    func photos() async -> [Photo]
    func videos() async -> [Photo]
    /// Frames of a video at these parts of its length, 0 to 1. Empty if the video is not on this Mac.
    func frames(_ id: String, at parts: [Double]) async -> [CGImage]
    /// Bytes that each photo takes, with its edits and the video of a Live Photo. Unknown ones are left out.
    func fileSizes(_ ids: [String]) async -> [String: Int64]
    /// Copies a file into the library. Takes over what the smaller photo knows and the file does not: date, place, favorite.
    func add(_ file: ImportFile, insteadOf smaller: Photo?) async throws
    /// Moves photos to "Recently Deleted". False if the user said no when macOS asked.
    func delete(_ ids: [String]) async throws -> Bool
}
