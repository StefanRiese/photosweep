import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import SweepCore
import Testing
import UniformTypeIdentifiers
@testable import PhotoSweep

/// A library with pictures from the demo, in sizes of its own, and with videos from files.
final class SmallLibrary: PhotoSource, @unchecked Sendable {
    let all: [Photo]
    let clips: [Photo]
    /// False if the videos are only in iCloud: then only their first picture is there.
    var hasVideoFiles = true
    var refused: Set<String> = []
    private(set) var loaded = 0
    private(set) var added: [(name: String, smaller: String?)] = []
    private(set) var deleted: [String] = []

    init(_ all: [Photo], clips: [Photo] = []) {
        self.all = all
        self.clips = clips
    }

    func requestAccess() async -> Bool { true }
    func photos() async -> [Photo] { all }
    func videos() async -> [Photo] { clips }
    func image(_ id: String, maxPixels: Int, download: Bool) async -> CGImage? {
        loaded += 1
        if id.hasPrefix("/") { return await ImportFiles().image(id, maxPixels: maxPixels, download: false) }
        return await DemoLibrary().image(id, maxPixels: maxPixels, download: false)
    }
    func frames(_ id: String, at parts: [Double]) async -> [CGImage] {
        hasVideoFiles ? await ImportFiles.frames(AVURLAsset(url: URL(filePath: id)), at: parts, maxPixels: Look.imageSize) : []
    }
    func fileSizes(_ ids: [String]) async -> [String: Int64] { [:] }
    func add(_ file: ImportFile, insteadOf smaller: Photo?) async throws {
        if refused.contains(file.url.lastPathComponent) { throw CocoaError(.fileReadCorruptFile) }
        added.append((file.url.lastPathComponent, smaller?.id))
    }
    func delete(_ ids: [String]) async throws -> Bool {
        deleted += ids
        return true
    }
}

@MainActor @Suite final class ImportTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "photosweep-import-\(UUID().uuidString)")

    init() throws {
        try FileManager.default.createDirectory(at: folder.appending(path: "inside"), withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    @discardableResult
    func save(_ image: CGImage?, _ name: String, quality: Double = 0.5, _ about: [CFString: Any] = [:]) throws -> URL {
        let url = folder.appending(path: name)
        let file = try #require(CGImageDestinationCreateWithURL(
            url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(
            file, try #require(image), about.merging([kCGImageDestinationLossyCompressionQuality: quality]) { a, _ in a } as CFDictionary)
        try #require(CGImageDestinationFinalize(file))
        return url
    }

    func photo(_ id: String, _ width: Int, _ height: Int, favorite: Bool = false, duration: Double? = nil) -> Photo {
        Photo(id: id, date: Date(timeIntervalSince1970: 0), width: width, height: height, isFavorite: favorite, duration: duration)
    }

    func compared(_ library: SmallLibrary, _ urls: [URL]? = nil, store: Store? = nil) async -> ImportModel {
        let model = ImportModel(source: library, store: store)
        model.open(urls ?? [folder])
        await model.wait()
        return model
    }

    func findings(_ model: ImportModel) -> [String: ImportFinding] {
        Dictionary(model.items.map { ($0.file.url.lastPathComponent, $0.finding) }, uniquingKeysWith: { a, _ in a })
    }

    /// Shows how far copies and other shots are apart.
    @Test func limitSeparatesCopiesFromOtherShots() async throws {
        var copies = 0.0, others = 255.0
        for scene in 0..<8 {
            let original = try #require(DemoLibrary.draw(scene: scene, shot: 0, width: Look.imageSize).flatMap { Look($0) })
            for (width, quality) in [(1600, 0.4), (1280, 0.7), (640, 0.5), (320, 0.5)] {
                let url = try save(DemoLibrary.draw(scene: scene, shot: 0, width: width), "a.jpg", quality: quality)
                let copy = try #require(await ImportFiles().image(url.path, maxPixels: Look.imageSize, download: false).flatMap { Look($0) })
                copies = max(copies, original.difference(to: copy))
                #expect(ImportMatcher.isCandidate(original.coarse, copy.coarse))
            }
            let next = try #require(DemoLibrary.draw(scene: scene, shot: 1, width: Look.imageSize).flatMap { Look($0) })
            others = min(others, original.difference(to: next))
        }
        for a in 0..<4 {
            let one = try #require(DemoLibrary.drawScreen(a, height: Look.imageSize).flatMap { Look($0) })
            let two = try #require(DemoLibrary.drawScreen(a + 1, height: Look.imageSize).flatMap { Look($0) })
            let difference = one.difference(to: two)
            print("Screens \(a) and \(a + 1): \(difference)")
            others = min(others, difference)
        }
        print("Largest difference of a copy \(copies), smallest of another shot \(others)")
        #expect(copies < ImportMatcher.maxDifference)
        #expect(others > ImportMatcher.maxDifference)
    }

    @Test func sortsFilesAndReplacesSmallerCopies() async throws {
        try save(DemoLibrary.draw(scene: 0, shot: 1, width: 1600), "known.jpg")
        try save(DemoLibrary.draw(scene: 1, shot: 0, width: 1600), "larger.jpg")
        try save(DemoLibrary.draw(scene: 3, shot: 0, width: 1600), "larger favorite.jpg")
        try save(DemoLibrary.draw(scene: 2, shot: 3, width: 1600), "inside/next shot.jpg")
        try save(DemoLibrary.draw(scene: 5, shot: 0, width: 1600), "new.jpg")
        try save(DemoLibrary.draw(scene: 5, shot: 0, width: 800), "new again.jpg")
        try Data("no image".utf8).write(to: folder.appending(path: "broken.jpg"))
        try Data("text".utf8).write(to: folder.appending(path: "_chat.txt"))
        let library = SmallLibrary([
            photo("0-0", 4032, 3024), photo("0-1", 4032, 3024), photo("1-0", 800, 600), photo("3-0", 800, 600, favorite: true),
            photo("2-0", 4032, 3024), photo("2-1", 4032, 3024), photo("s-0", 1290, 2796), photo("gone", 4032, 3024),
        ])
        library.refused = ["new.jpg"]
        let store = Store(folder: folder.appending(path: ".store"), version: "1")
        let model = await compared(library, store: store)
        try #require(model.phase == .reviewing)
        let found = findings(model)
        #expect(found["known.jpg"] == .inLibrary("0-1"))
        #expect(found["larger.jpg"] == .larger(than: "1-0"))
        #expect(found["larger favorite.jpg"] == .larger(than: "3-0"))
        #expect(found["next shot.jpg"] == .new)
        #expect(found["new.jpg"] == .new)
        let new = try #require(model.items.first { $0.file.url.lastPathComponent == "new.jpg" })
        #expect(found["new again.jpg"] == .repeated(new.id))
        #expect(found.count == 6)
        #expect(model.unreadable.map(\.lastPathComponent) == ["broken.jpg"])
        #expect(model.unknownCount == 1)
        #expect(model.chosenCount == 4)
        #expect(library.added.isEmpty && library.deleted.isEmpty)

        model.importChosen()
        await model.wait()
        #expect(model.phase == .finished)
        #expect(model.importedCount == 3)
        #expect(model.failed.map(\.lastPathComponent) == ["new.jpg"])
        #expect(library.added.count == 3)
        #expect(library.added.first { $0.name == "larger.jpg" }?.smaller == "1-0")
        #expect(library.deleted.isEmpty)
        #expect(Set(model.replaced.map(\.id)) == ["1-0", "3-0"])
        // The favorite stays unless it is chosen.
        #expect(model.replaced.filter(\.isDeleted).map(\.id) == ["1-0"])
        await model.deleteSmaller()
        #expect(library.deleted == ["1-0"])
        #expect(model.replaced.isEmpty)
        #expect(model.changedLibrary)

        // The looks are saved: another import loads only candidates and what was missing.
        let again = SmallLibrary(library.all)
        #expect(await compared(again, [folder.appending(path: "known.jpg")], store: store).items.count == 1)
        #expect(again.loaded < library.all.count)
    }

    @Test func aTurnedPhotoIsRecognized() async throws {
        // Saved on its side, with a note to turn it, as phones do.
        let image = try #require(DemoLibrary.drawScreen(0, height: 1600))
        let c = try #require(CGContext(
            data: nil, width: image.height, height: image.width, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        c.translateBy(x: CGFloat(image.height), y: 0)
        c.rotate(by: .pi / 2)
        c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        try save(c.makeImage(), "turned.jpg", quality: 0.8, [kCGImagePropertyOrientation: 6])
        let model = await compared(SmallLibrary([photo("s-0", 1290, 2796), photo("s-1", 1290, 2796)]))
        #expect(model.items.first.map { $0.file.height > $0.file.width } == true)
        #expect(findings(model) == ["turned.jpg": .inLibrary("s-0")])
    }

    @Test func nothingToImport() async throws {
        let model = await compared(SmallLibrary([]))
        #expect(model.phase == .choosing)
        #expect(model.foundNothing)
    }

    // MARK: Videos

    /// A pan over one scene.
    func saveVideo(_ name: String, scene: Int, width: Int, seconds: Double = 2, liveID: String? = nil) async throws -> URL {
        let url = folder.appending(path: name)
        let height = width * 3 / 4
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height])
        if let liveID {
            let item = AVMutableMetadataItem()
            item.identifier = .quickTimeMetadataContentIdentifier
            item.dataType = kCMMetadataBaseDataType_UTF8 as String
            item.value = liveID as NSString
            writer.metadata = [item]
        }
        writer.add(input)
        try #require(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<Int(seconds * 10) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, try #require(adaptor.pixelBufferPool), &buffer)
            let pixels = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            let c = try #require(CGContext(
                data: CVPixelBufferGetBaseAddress(pixels), width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(pixels), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue))
            c.draw(try #require(DemoLibrary.draw(scene: scene, shot: frame / 4, width: width)),
                   in: CGRect(x: 0, y: 0, width: width, height: height))
            CVPixelBufferUnlockBaseAddress(pixels, [])
            #expect(adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        try #require(writer.status == .completed)
        return url
    }

    @Test(arguments: [true, false]) func findsVideosInAnotherResolution(hasVideoFiles: Bool) async throws {
        let original = try await saveVideo("inside/original.mov", scene: 1, width: 960)
        let other = try await saveVideo("inside/other.mov", scene: 4, width: 960)
        let small = try await saveVideo("small.mov", scene: 1, width: 480)
        let long = try await saveVideo("long.mov", scene: 1, width: 480, seconds: 3)
        let new = try await saveVideo("new.mov", scene: 6, width: 480)
        let library = SmallLibrary([], clips: [
            photo(original.path, 960, 720, duration: 2), photo(other.path, 960, 720, duration: 2)])
        library.hasVideoFiles = hasVideoFiles
        let model = await compared(library, [small, long, new])
        #expect(findings(model) == ["small.mov": .inLibrary(original.path), "long.mov": .new, "new.mov": .new])
        #expect(model.items.allSatisfy { $0.file.isVideo })
    }

    @Test func livePhotoIsOneItem() async throws {
        let id = UUID().uuidString
        try save(DemoLibrary.draw(scene: 2, shot: 0, width: 800), "live.jpg", [kCGImagePropertyMakerAppleDictionary: ["17": id]])
        let video = try await saveVideo("live.mov", scene: 2, width: 480, liveID: id)
        let model = await compared(SmallLibrary([]))
        #expect(model.items.map(\.file.url.lastPathComponent) == ["live.jpg"])
        #expect(model.items.first?.file.liveVideo?.lastPathComponent == video.lastPathComponent)
    }
}
