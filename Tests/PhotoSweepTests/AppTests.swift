import Foundation
import SweepCore
import Testing
import Vision
@testable import PhotoSweep

@Suite struct AnalyzerTests {
    @Test func distanceMatchesVision() throws {
        let a = try #require(DemoLibrary.draw(scene: 1, shot: 0, width: 448).flatMap(Analyzer.featurePrint))
        let b = try #require(DemoLibrary.draw(scene: 4, shot: 0, width: 448).flatMap(Analyzer.featurePrint))
        var expected: Float = 0
        try a.computeDistance(&expected, to: b)
        let own = try #require(Analysis(fingerprint: Analyzer.values(a), score: nil)
            .distance(to: Analysis(fingerprint: Analyzer.values(b), score: nil)))
        print("Vision distance \(expected), own distance \(own), \(a.elementCount) values")
        #expect(abs(own - Double(expected)) < 0.01)
    }
}

@MainActor @Suite struct ModelTests {
    func scanned(_ source: PhotoSource = DemoLibrary(), store: Store? = nil) async throws -> LibraryModel {
        let model = LibraryModel(source: source, store: store)
        model.filter.order = .oldest
        model.startScan()
        for _ in 0..<600 where model.phase != .ready { try await Task.sleep(for: .milliseconds(100)) }
        try #require(model.phase == .ready)
        return model
    }

    @Test func demoScenesBecomeGroups() async throws {
        let model = try await scanned()
        #expect(model.unreadable == 0)
        #expect(model.review.groups.map(\.photos.count) == [6, 3, 9, 2, 5, 14, 4, 7])
        #expect(model.groupID == "0-0")
    }

    @Test func reviewingAGroup() async throws {
        let model = try await scanned()
        model.select("0-0")
        model.moveFocus(by: 1, extend: false)
        model.moveFocus(by: 1, extend: true)
        #expect(model.selection == ["0-1", "0-2"])
        model.markAll(.delete)
        model.confirm()
        #expect(model.asksToDeleteAll)
        #expect(model.review.confirmedDeletions.isEmpty)
        model.markSelection(.keep)
        model.confirm()
        #expect(model.review.confirmedDeletions == ["0-0", "0-3", "0-4", "0-5"])
        #expect(model.groupID == "1-0")
        model.skip()
        #expect(model.groupID == "2-0")
    }

    @Test func zoomStaysWithinAStack() async throws {
        let model = try await scanned()
        model.zoom.multiply(by: 3)
        model.select("0-3")
        #expect(model.zoom.scale == 3)
        model.confirm()
        #expect(!model.zoom.isZoomed)
    }

    @Test func filterMovesToAVisibleGroup() async throws {
        let model = try await scanned()
        model.show("1-0")
        model.filter.minPhotos = 5
        #expect(model.visible.map(\.id) == ["0-0", "2-0", "4-0", "5-0", "7-0"])
        #expect(model.groupID == "0-0")
        for _ in 0..<5 { model.confirm() }
        #expect(model.visible.isEmpty)
        #expect(model.group == nil)
        model.filter.minPhotos = 2
        #expect(model.visible.map(\.id) == ["1-0", "3-0", "6-0"])
    }

    @Test func secondStartDoesNotAnalyzeAgain() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "photosweep-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Store(folder: folder, version: Analyzer.version)
        let first = try await scanned(store: store)
        first.confirm()
        first.saveChoices()

        // Has the photos, but no images: only saved results can produce groups.
        let second = try await scanned(BlindLibrary(), store: store)
        #expect(second.hasSavedScan)
        #expect(second.unreadable == 0)
        #expect(second.review.groups == first.review.groups)
        #expect(second.review.state("0-0") == .confirmed)
        #expect(second.review.confirmedDeletions == first.review.confirmedDeletions)
    }
}

@MainActor @Suite struct CleanupTests {
    @Test func rescuingAPhotoLeavesTheOthersMarked() async throws {
        let model = try await ModelTests().scanned()
        model.markAll(.delete)
        model.confirm(evenIfNothingIsKept: true)
        model.rescue("0-2")
        #expect(model.review.state("0-0") == .confirmed)
        #expect(model.photosToDelete.map(\.id) == ["0-0", "0-1", "0-3", "0-4", "0-5"])
    }

    /// Records what would be deleted.
    final class Recorder: PhotoSource, @unchecked Sendable {
        var deleted: [String] = []
        var answer: Result<Bool, Error> = .success(true)
        func requestAccess() async -> Bool { true }
        func photos() async -> [Photo] { await DemoLibrary().photos().filter { !deleted.contains($0.id) } }
        func image(_ id: String, maxPixels: Int, download: Bool) async -> CGImage? {
            await DemoLibrary().image(id, maxPixels: maxPixels, download: download)
        }
        func delete(_ ids: [String]) async throws -> Bool {
            let ok = try answer.get()
            if ok { deleted += ids }
            return ok
        }
    }

    @Test func onlyConfirmedMarksAreDeletedAlsoAfterARestart() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "photosweep-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Store(folder: folder, version: Analyzer.version)
        let library = Recorder()
        let before = try await ModelTests().scanned(library, store: store)
        before.markAll(.keep)
        before.select("0-3")
        before.markSelection(.delete)
        before.confirm()
        before.markAll(.delete) // stack 1 is marked, but not confirmed
        before.saveChoices()
        #expect(library.deleted.isEmpty)

        let model = try await ModelTests().scanned(library, store: store)
        #expect(model.photosToDelete.map(\.id) == ["0-3"])
        library.answer = .success(false)
        await model.cleanUp(model.photosToDelete)
        #expect(model.photosToDelete.map(\.id) == ["0-3"])
        library.answer = .failure(CocoaError(.fileWriteUnknown))
        await model.cleanUp(model.photosToDelete)
        #expect(model.cleanupError != nil)
        #expect(library.deleted.isEmpty)
        library.answer = .success(true)
        await model.cleanUp(model.photosToDelete)
        #expect(library.deleted == ["0-3"])
        #expect(model.photosToDelete.isEmpty)
        #expect(model.review.state("0-0") == .confirmed)

        let after = try await ModelTests().scanned(library, store: store)
        #expect(after.review.state("0-0") == .confirmed)
        #expect(after.photosToDelete.isEmpty)
        #expect(after.review.mark("1-0") == .delete)
    }
}

struct BlindLibrary: PhotoSource {
    func requestAccess() async -> Bool { true }
    func photos() async -> [Photo] { await DemoLibrary().photos() }
    func image(_ id: String, maxPixels: Int, download: Bool) async -> CGImage? { nil }
    func delete(_ ids: [String]) async throws -> Bool { false }
}
