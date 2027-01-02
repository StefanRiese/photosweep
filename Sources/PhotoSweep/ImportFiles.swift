import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import SweepCore
import UniformTypeIdentifiers

/// Something that shows pictures by ID.
protocol ImageSource: Sendable {
    /// `maxPixels` is the wanted length of the longer side.
    /// With `download`, a photo that is only in iCloud is loaded from there.
    func image(_ id: String, maxPixels: Int, download: Bool) async -> CGImage?
}

/// Photos and videos on the disk. They are only read, never changed. The ID is the path.
struct ImportFiles: ImageSource {
    /// Every photo and video in these files and folders, also in folders inside them.
    static func find(_ chosen: [URL]) -> [URL] {
        var found: [String: URL] = [:]
        func add(_ url: URL) {
            guard let type = try? url.resourceValues(forKeys: [.contentTypeKey, .isRegularFileKey]),
                  type.isRegularFile == true, let type = type.contentType,
                  type.conforms(to: .image) || type.conforms(to: .movie) else { return }
            found[url.standardizedFileURL.path] = url.standardizedFileURL
        }
        for url in chosen {
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { add(url); continue }
            // Not inside packages: a Photos library is one.
            let files = FileManager.default.enumerator(
                at: url, includingPropertiesForKeys: [.contentTypeKey, .isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants])
            while let file = files?.nextObject() as? URL { add(file) }
        }
        return found.values.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    /// Nil if it cannot be read.
    static func read(_ url: URL) async -> ImportFile? {
        let type = try? url.resourceValues(forKeys: [.contentTypeKey, .creationDateKey, .contentModificationDateKey])
        let dates = [type?.creationDate, type?.contentModificationDate].compactMap { $0 }
        let guess = ImportFile.date(inName: url.lastPathComponent) ?? dates.min()
        if type?.contentType?.conforms(to: .movie) == true { return await readVideo(url, guess) }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let about = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = about[kCGImagePropertyPixelWidth] as? Int,
              let height = about[kCGImagePropertyPixelHeight] as? Int else { return nil }
        let isOnItsSide = (about[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
        let exif = about[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let apple = about[kCGImagePropertyMakerAppleDictionary] as? [String: Any]
        return ImportFile(
            url: url, width: isOnItsSide ? height : width, height: isOnItsSide ? width : height,
            hasDate: exif?[kCGImagePropertyExifDateTimeOriginal] != nil,
            hasPlace: about[kCGImagePropertyGPSDictionary] != nil, guessedDate: guess, liveID: apple?["17"] as? String)
    }

    private static func readVideo(_ url: URL, _ guess: Date?) async -> ImportFile? {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration).seconds, duration.isFinite,
              let track = try? await asset.loadTracks(withMediaType: .video).first,
              let (size, turn) = try? await track.load(.naturalSize, .preferredTransform) else { return nil }
        let shown = CGRect(origin: .zero, size: size).applying(turn)
        let about = (try? await asset.load(.metadata)) ?? []
        func has(_ id: AVMetadataIdentifier) -> AVMetadataItem? {
            AVMetadataItem.metadataItems(from: about, filteredByIdentifier: id).first
        }
        let liveID = try? await has(.quickTimeMetadataContentIdentifier)?.load(.stringValue)
        return ImportFile(
            url: url, width: Int(shown.width.rounded()), height: Int(shown.height.rounded()), duration: duration,
            hasDate: has(.quickTimeMetadataCreationDate) != nil,
            hasPlace: has(.quickTimeMetadataLocationISO6709) != nil, guessedDate: guess, liveID: liveID)
    }

    func image(_ id: String, maxPixels: Int, download: Bool) async -> CGImage? {
        let url = URL(filePath: id)
        let type = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType
        if type?.conforms(to: .movie) == true {
            return await Self.frames(AVURLAsset(url: url), at: [0], maxPixels: maxPixels).first
        }
        return await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            ] as CFDictionary)
        }.value
    }

    /// Frames at these parts of the whole length, 0 to 1. Empty if one is missing.
    static func frames(_ asset: AVAsset, at parts: [Double], maxPixels: Int) async -> [CGImage] {
        guard let duration = try? await asset.load(.duration).seconds, duration.isFinite else { return [] }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxPixels, height: maxPixels)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        var frames: [CGImage] = []
        for part in parts {
            let time = CMTime(seconds: duration * part, preferredTimescale: 600)
            guard let frame = try? await generator.image(at: time).image else { return [] }
            frames.append(frame)
        }
        return frames
    }
}

extension Look {
    /// Size of the image to ask for. Copies are compared in the same size, whatever they have.
    static let imageSize = 300

    init?(_ image: CGImage) {
        let side = Look.side
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
                data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            let all = CGRect(x: 0, y: 0, width: side, height: side)
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(all)
            context.interpolationQuality = .high
            context.draw(image, in: all)
            return true
        }
        guard drawn else { return nil }
        self.init(pixels: pixels)
    }
}
