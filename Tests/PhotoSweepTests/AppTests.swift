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
    func scanned() async throws -> LibraryModel {
        let model = LibraryModel(source: DemoLibrary())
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
}
