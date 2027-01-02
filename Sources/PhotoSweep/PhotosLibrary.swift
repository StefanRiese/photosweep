import AppKit
import AVFoundation
import Photos
import SweepCore

/// The Apple Photos library through PhotoKit. Only `add` and `delete` change it.
final class PhotosLibrary: PhotoSource, @unchecked Sendable {
    private let lock = NSLock()
    private var assets: [String: PHAsset] = [:]
    private var videoAssets: [String: PHAsset] = [:]

    private func asset(_ id: String) -> PHAsset? { lock.withLock { assets[id] ?? videoAssets[id] } }

    func requestAccess() async -> Bool {
        // PhotoKit has no read-only permission, "read and write" is the only one that can read.
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return status == .authorized || status == .limited
    }

    func photos() async -> [Photo] {
        await Task.detached(priority: .userInitiated) { self.fetch() }.value
    }

    private func fetch() -> [Photo] {
        let options = PHFetchOptions()
        options.includeAssetSourceTypes = [.typeUserLibrary]
        options.includeAllBurstAssets = true
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let result = PHAsset.fetchAssets(with: .image, options: options)
        var found: [String: PHAsset] = [:]
        var photos: [Photo] = []
        result.enumerateObjects { asset, _, _ in
            // Without a date a photo cannot be part of a sequence.
            guard let date = asset.creationDate else { return }
            found[asset.localIdentifier] = asset
            photos.append(Photo(
                id: asset.localIdentifier, date: date,
                width: asset.pixelWidth, height: asset.pixelHeight,
                isFavorite: asset.isFavorite, isEdited: asset.hasAdjustments,
                burstID: asset.burstIdentifier,
                isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot), modified: asset.modificationDate))
        }
        lock.withLock { assets = found }
        return photos
    }

    func videos() async -> [Photo] {
        await Task.detached(priority: .userInitiated) {
            let options = PHFetchOptions()
            options.includeAssetSourceTypes = [.typeUserLibrary]
            var found: [String: PHAsset] = [:]
            var videos: [Photo] = []
            PHAsset.fetchAssets(with: .video, options: options).enumerateObjects { asset, _, _ in
                found[asset.localIdentifier] = asset
                videos.append(Photo(
                    id: asset.localIdentifier, date: asset.creationDate ?? .distantPast,
                    width: asset.pixelWidth, height: asset.pixelHeight,
                    isFavorite: asset.isFavorite, isEdited: asset.hasAdjustments,
                    modified: asset.modificationDate, duration: asset.duration))
            }
            self.lock.withLock { self.videoAssets = found }
            return videos
        }.value
    }

    func frames(_ id: String, at parts: [Double]) async -> [CGImage] {
        guard let asset = asset(id) else { return [] }
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = false
        options.version = .current
        let video: AVAsset? = await withCheckedContinuation { continuation in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { video, _, _ in
                continuation.resume(returning: video)
            }
        }
        guard let video else { return [] }
        return await ImportFiles.frames(video, at: parts, maxPixels: Look.imageSize)
    }

    func add(_ file: ImportFile, insteadOf smaller: Photo?) async throws {
        let old = smaller.flatMap { asset($0.id) }
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: file.isVideo ? .video : .photo, fileURL: file.url, options: nil)
            if let video = file.liveVideo { request.addResource(with: .pairedVideo, fileURL: video, options: nil) }
            // Photos reads the date and place in the file by itself.
            if !file.hasDate, let date = old?.creationDate ?? file.guessedDate { request.creationDate = date }
            if !file.hasPlace, let place = old?.location { request.location = place }
            if let old { request.isFavorite = old.isFavorite }
        }
    }

    func image(_ id: String, maxPixels: Int, download: Bool) async -> CGImage? {
        guard let asset = asset(id) else { return nil }
        if let image = await request(asset, maxPixels: maxPixels, mode: .highQualityFormat, network: download) {
            return image
        }
        // The original is not on this Mac: a smaller preview usually is.
        return await request(asset, maxPixels: maxPixels, mode: .fastFormat, network: false)
    }

    func fileSizes(_ ids: [String]) async -> [String: Int64] {
        let wanted = ids.compactMap(asset)
        return await Task.detached(priority: .utility) {
            var sizes: [String: Int64] = [:]
            for asset in wanted {
                let known = PHAssetResource.assetResources(for: asset).compactMap(Self.size)
                if !known.isEmpty { sizes[asset.localIdentifier] = known.reduce(0, +) }
            }
            return sizes
        }.value
    }

    /// PhotoKit knows the size but has no official way to ask for it. If this one goes away, no size is shown.
    private static func size(_ resource: PHAssetResource) -> Int64? {
        guard resource.responds(to: NSSelectorFromString("fileSize")) else { return nil }
        return (resource.value(forKey: "fileSize") as? NSNumber)?.int64Value
    }

    func delete(_ ids: [String]) async throws -> Bool {
        let doomed = ids.compactMap(asset)
        guard !doomed.isEmpty else { return true }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(doomed as NSArray)
            }
            return true
        } catch let error as PHPhotosError where error.code == .userCancelled {
            return false
        }
    }

    private func request(
        _ asset: PHAsset, maxPixels: Int, mode: PHImageRequestOptionsDeliveryMode, network: Bool
    ) async -> CGImage? {
        let options = PHImageRequestOptions()
        // Both modes used here call back exactly once.
        options.deliveryMode = mode
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = network
        options.version = .current
        let size = CGSize(width: maxPixels, height: maxPixels)
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(
                for: asset, targetSize: size, contentMode: .aspectFit, options: options
            ) { image, _ in
                continuation.resume(returning: image?.cgImage(forProposedRect: nil, context: nil, hints: nil))
            }
        }
    }
}
