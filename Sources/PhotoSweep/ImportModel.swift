import AVFoundation
import CoreGraphics
import Foundation
import Observation
import SweepCore

/// Brings photos and videos from the disk into the library, without those that it already has.
@MainActor @Observable
final class ImportModel {
    enum Phase: Equatable {
        case choosing, denied, reading, reviewing, finished
        /// Looks at the library once. The next import only needs new photos.
        case learning(done: Int, total: Int)
        case comparing(done: Int, total: Int)
        case importing(done: Int, total: Int)
    }

    struct Item: Identifiable, Equatable {
        let file: ImportFile
        let finding: ImportFinding
        var isChosen: Bool
        var id: String { file.id }
    }

    /// A smaller copy in the library, after the larger file was imported.
    struct Replaced: Identifiable, Equatable {
        let file: ImportFile
        let photo: Photo
        var isDeleted: Bool
        var id: String { photo.id }
    }

    let source: PhotoSource
    private(set) var phase = Phase.choosing
    private(set) var items: [Item] = []
    /// Files that are no readable photo or video.
    private(set) var unreadable: [URL] = []
    /// Photos of the library that could not be compared, usually because they are only in iCloud.
    private(set) var unknownCount = 0
    private(set) var foundNothing = false

    private(set) var importedCount = 0
    private(set) var failed: [URL] = []
    private(set) var replaced: [Replaced] = []
    private(set) var deletedCount = 0
    private(set) var isDeleting = false
    private(set) var deleteError: String?
    /// True until the stacks are made again with the new photos.
    var changedLibrary = false

    private let store: Store?
    private var library: [String: Photo] = [:]
    private var work: Task<Void, Never>?

    init(source: PhotoSource, store: Store? = nil) {
        self.source = source
        self.store = store
    }

    func photo(_ id: String) -> Photo? { library[id] }
    var chosenCount: Int { items.filter(\.isChosen).count }

    // MARK: Comparing

    func open(_ urls: [URL]) {
        // Not while photos are being imported or a question is open.
        guard phase == .choosing, !urls.isEmpty else { return }
        work = Task {
            await compare(urls)
            if Task.isCancelled { startOver() }
        }
    }

    func cancel() { work?.cancel() }

    func startOver() {
        phase = .choosing
        items = []
        unreadable = []
        unknownCount = 0
        foundNothing = false
        importedCount = 0
        failed = []
        replaced = []
        deletedCount = 0
        deleteError = nil
        library = [:]
    }

    /// Waits until comparing or importing is done.
    func wait() async { await work?.value }

    private func compare(_ urls: [URL]) async {
        foundNothing = false
        phase = .reading
        guard await source.requestAccess() else { phase = .denied; return }
        let found = await Task.detached { ImportFiles.find(urls) }.value
        var read: [URL: ImportFile] = [:]
        await Self.each(found, { await ImportFiles.read($0) }) { url, file in
            if let file { read[url] = file }
        }
        unreadable = found.filter { read[$0] == nil }
        let files = ImportFile.joiningLivePhotos(found.compactMap { read[$0] })
        guard !Task.isCancelled else { return }
        guard !files.isEmpty else {
            startOver()
            foundNothing = true
            return
        }

        let photos = files.contains { !$0.isVideo } ? await source.photos() : []
        let videos = files.contains(where: \.isVideo) ? await source.videos() : []
        library = Dictionary((photos + videos).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let known = await learn(photos)
        guard !Task.isCancelled else { return }

        var findings: [String: ImportFinding] = [:]
        var looks: [String: [UInt8]] = [:]
        var done = 0
        phase = .comparing(done: 0, total: files.count)
        let source = source
        await Self.each(files, { await Self.compare($0, with: known, videos, in: source) }) { file, result in
            findings[file.id] = result?.finding
            looks[file.id] = result?.coarse
            done += 1
            self.phase = .comparing(done: done, total: files.count)
        }
        guard !Task.isCancelled else { return }
        let repeated = await Self.repeated(files.filter { file in
            switch findings[file.id] {
            case .new, .larger: true
            default: false
            }
        }, looks: looks)
        guard !Task.isCancelled else { return }
        unreadable += files.filter { findings[$0.id] == nil }.map(\.url)
        items = files.compactMap { file in
            guard let finding = repeated[file.id].map(ImportFinding.repeated) ?? findings[file.id] else { return nil }
            switch finding {
            case .new, .larger: return Item(file: file, finding: finding, isChosen: true)
            case .inLibrary, .repeated: return Item(file: file, finding: finding, isChosen: false)
            }
        }
        phase = .reviewing
    }

    /// Makes the coarse look of every photo that has none yet.
    private func learn(_ photos: [Photo]) async -> [ImportMatcher.Known] {
        guard !photos.isEmpty else { return [] }
        let store = store
        var looks = await Task.detached { store?.loadLooks(for: photos) ?? [:] }.value
        let missing = photos.filter { looks[$0.id] == nil }
        func save() async {
            let looks = looks
            await Task.detached {
                do { try store?.saveLooks(looks, for: photos) } catch { NSLog("Could not save the looks: \(error)") }
            }.value
        }
        if !missing.isEmpty {
            let source = source
            var done = 0
            phase = .learning(done: 0, total: missing.count)
            await Self.each(missing, { await Self.look($0.id, $0.width, $0.height, in: source)?.coarse }) { photo, coarse in
                looks[photo.id] = coarse
                done += 1
                if done % 20 == 0 || done == missing.count { self.phase = .learning(done: done, total: missing.count) }
            }
            // Also what is done so far, if it was stopped.
            await save()
        }
        unknownCount = photos.filter { looks[$0.id] == nil }.count
        return photos.compactMap { photo in looks[photo.id].map { .init(photo: photo, coarse: $0) } }
    }

    /// Nil if the image cannot be loaded, or only as a cropped preview.
    private nonisolated static func look(
        _ id: String, _ width: Int, _ height: Int, in source: some ImageSource
    ) async -> Look? {
        guard let image = await source.image(id, maxPixels: Look.imageSize, download: false),
              ImportMatcher.sameShape((image.width, image.height), (width, height)) else { return nil }
        return Look(image)
    }

    private struct Result: Sendable {
        let finding: ImportFinding
        let coarse: [UInt8]
    }

    private nonisolated static func compare(
        _ file: ImportFile, with photos: [ImportMatcher.Known], _ videos: [Photo], in source: PhotoSource
    ) async -> Result? {
        guard let own = await look(file.id, file.width, file.height, in: ImportFiles()) else { return nil }
        var copies: [(photo: Photo, difference: Double)] = []
        if let duration = file.duration {
            for video in videos where ImportMatcher.sameLength(duration, video.duration ?? 0)
                && ImportMatcher.sameShape((file.width, file.height), (video.width, video.height)) {
                let frames = await source.frames(video.id, at: frameParts).compactMap { Look($0) }
                let difference: Double?
                if frames.isEmpty {
                    // The video is only in iCloud. Its first picture is usually on this Mac.
                    difference = await look(video.id, video.width, video.height, in: source)?.difference(to: own)
                } else {
                    difference = Self.difference(frames, await Self.frames(of: file))
                }
                if let difference, difference <= ImportMatcher.maxFrameDifference { copies.append((video, difference)) }
            }
        } else {
            for photo in ImportMatcher.candidates(for: own.coarse, width: file.width, height: file.height, in: photos) {
                guard let other = await look(photo.id, photo.width, photo.height, in: source) else { continue }
                let difference = own.difference(to: other)
                if difference <= ImportMatcher.maxDifference { copies.append((photo, difference)) }
            }
        }
        return Result(finding: ImportMatcher.finding(pixels: file.pixels, copies: copies), coarse: own.coarse)
    }

    private nonisolated static let frameParts = [0.1, 0.5, 0.9]

    private nonisolated static func frames(of file: ImportFile) async -> [Look] {
        await ImportFiles.frames(AVURLAsset(url: file.url), at: frameParts, maxPixels: Look.imageSize).compactMap { Look($0) }
    }

    /// The largest difference of two rows of frames.
    private nonisolated static func difference(_ a: [Look], _ b: [Look]) -> Double? {
        guard a.count == b.count else { return nil }
        return zip(a, b).map { $0.difference(to: $1) }.max()
    }

    /// Chosen files that show the same as a larger one, with the ID of that one.
    private nonisolated static func repeated(_ files: [ImportFile], looks: [String: [UInt8]]) async -> [String: String] {
        var kept: [ImportFile] = []
        var repeated: [String: String] = [:]
        for file in files.sorted(by: { $0.pixels > $1.pixels }) {
            if Task.isCancelled { break }
            guard let coarse = looks[file.id] else { continue }
            var same: ImportFile?
            for other in kept where other.isVideo == file.isVideo
                && ImportMatcher.sameShape((file.width, file.height), (other.width, other.height)) {
                guard let coarseOther = looks[other.id], ImportMatcher.isCandidate(coarse, coarseOther) else { continue }
                if let duration = file.duration {
                    guard ImportMatcher.sameLength(duration, other.duration ?? 0),
                          let difference = difference(await frames(of: file), await frames(of: other)),
                          difference <= ImportMatcher.maxFrameDifference else { continue }
                } else {
                    guard let a = await look(file.id, file.width, file.height, in: ImportFiles()),
                          let b = await look(other.id, other.width, other.height, in: ImportFiles()),
                          a.difference(to: b) <= ImportMatcher.maxDifference else { continue }
                }
                same = other
                break
            }
            if let same { repeated[file.id] = same.id } else { kept.append(file) }
        }
        return repeated
    }

    /// Works on a few at a time and hands over each result. Stops early if the task is cancelled.
    private static func each<Input: Sendable, Output: Sendable>(
        _ all: [Input], _ work: @escaping @Sendable (Input) async -> Output, _ use: (Input, Output) -> Void
    ) async {
        await withTaskGroup(of: (Input, Output).self) { tasks in
            var waiting = all.makeIterator()
            func addNext() {
                guard !Task.isCancelled, let next = waiting.next() else { return }
                tasks.addTask(priority: .userInitiated) { (next, await work(next)) }
            }
            for _ in 0..<6 { addNext() }
            for await (input, output) in tasks {
                use(input, output)
                addNext()
            }
        }
    }

    // MARK: Importing

    func toggle(_ id: String) {
        guard phase == .reviewing, let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].isChosen.toggle()
    }

    func importChosen() {
        let chosen = items.filter(\.isChosen)
        guard phase == .reviewing, !chosen.isEmpty else { return }
        phase = .importing(done: 0, total: chosen.count)
        work = Task {
            for (number, item) in chosen.enumerated() {
                if Task.isCancelled { break }
                var smaller: Photo?
                if case .larger(let id) = item.finding { smaller = library[id] }
                do {
                    try await source.add(item.file, insteadOf: smaller)
                    importedCount += 1
                    changedLibrary = true
                    if let smaller, !replaced.contains(where: { $0.id == smaller.id }) {
                        // Favorites and edited photos start as "keep", as everywhere.
                        replaced.append(Replaced(
                            file: item.file, photo: smaller, isDeleted: !smaller.isFavorite && !smaller.isEdited))
                    }
                } catch {
                    NSLog("Could not import \(item.file.url.lastPathComponent): \(error)")
                    failed.append(item.file.url)
                }
                phase = .importing(done: number + 1, total: chosen.count)
            }
            phase = .finished
        }
    }

    // MARK: Smaller copies

    func toggleReplaced(_ id: String) {
        guard !isDeleting, let index = replaced.firstIndex(where: { $0.id == id }) else { return }
        replaced[index].isDeleted.toggle()
    }

    func keepSmaller() { replaced = [] }

    func deleteSmaller() async {
        let ids = replaced.filter(\.isDeleted).map(\.id)
        guard !isDeleting, !ids.isEmpty else { return }
        isDeleting = true
        deleteError = nil
        defer { isDeleting = false }
        do {
            guard try await source.delete(ids) else { return }
            deletedCount = ids.count
            changedLibrary = true
            replaced = []
        } catch {
            deleteError = error.localizedDescription
        }
    }
}
