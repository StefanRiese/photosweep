import CoreGraphics
import SweepCore

/// Where photos come from: the Photos library, or generated pictures for the demo.
/// There is deliberately no way to change or delete anything here.
protocol PhotoSource: Sendable {
    func requestAccess() async -> Bool
    func photos() async -> [Photo]
    /// `maxPixels` is the wanted length of the longer side.
    /// With `download`, a photo that is only in iCloud is loaded from there.
    func image(_ id: String, maxPixels: Int, download: Bool) async -> CGImage?
}
