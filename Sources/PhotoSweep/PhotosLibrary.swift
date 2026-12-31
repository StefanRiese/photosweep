import AppKit
import Photos
import SweepCore

/// The Apple Photos library through PhotoKit. `delete` is the only function that changes it.
final class PhotosLibrary: PhotoSource, @unchecked Sendable {
    private let lock = NSLock()
    private var assets: [String: PHAsset] = [:]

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

    func image(_ id: String, maxPixels: Int, download: Bool) async -> CGImage? {
        guard let asset = lock.withLock({ assets[id] }) else { return nil }
        if let image = await request(asset, maxPixels: maxPixels, mode: .highQualityFormat, network: download) {
            return image
        }
        // The original is not on this Mac: a smaller preview usually is.
        return await request(asset, maxPixels: maxPixels, mode: .fastFormat, network: false)
    }

    func fileSizes(_ ids: [String]) async -> [String: Int64] {
        let wanted = lock.withLock { ids.compactMap { assets[$0] } }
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
        let doomed = lock.withLock { ids.compactMap { assets[$0] } }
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
