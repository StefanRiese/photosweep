import Foundation
import Testing
@testable import SweepCore

func photo(_ id: String, _ seconds: Double, favorite: Bool = false, edited: Bool = false, burst: String? = nil) -> Photo {
    Photo(id: id, date: Date(timeIntervalSince1970: seconds), isFavorite: favorite, isEdited: edited, burstID: burst)
}

/// One-dimensional fingerprints, so the distance is simply the difference.
func analyses(_ values: [String: Float]) -> [String: Analysis] {
    values.mapValues { Analysis(fingerprint: [$0], score: nil) }
}

func ids(_ groups: [PhotoGroup]) -> [[String]] { groups.map { $0.photos.map(\.id) } }

@Suite struct GrouperTests {
    let settings = GroupingSettings(maxGap: 30, maxDistance: 0.5)

    @Test func sameSceneBecomesOneGroupInTimeOrder() {
        let groups = Grouper.groups(
            [photo("c", 20), photo("a", 0), photo("b", 10)],
            analyses: analyses(["a": 0, "b": 0.1, "c": 0.2]), settings: settings)
        #expect(ids(groups) == [["a", "b", "c"]])
    }

    @Test func longPauseSplits() {
        let photos = [photo("a", 0), photo("b", 30), photo("c", 61), photo("d", 62)]
        let groups = Grouper.groups(
            photos, analyses: analyses(["a": 0, "b": 0, "c": 0, "d": 0]), settings: settings)
        #expect(ids(groups) == [["a", "b"], ["c", "d"]])
    }

    @Test func differentScenesStayApart() {
        let groups = Grouper.groups(
            [photo("a", 0), photo("b", 5)], analyses: analyses(["a": 0, "b": 1]), settings: settings)
        #expect(groups.isEmpty)
    }

    @Test func alternatingSubjectsBecomeTwoGroups() {
        let photos = [photo("a1", 0), photo("b1", 5), photo("a2", 10), photo("b2", 15)]
        let groups = Grouper.groups(
            photos, analyses: analyses(["a1": 0, "b1": 5, "a2": 0.1, "b2": 5.1]), settings: settings)
        #expect(ids(groups) == [["a1", "a2"], ["b1", "b2"]])
    }

    @Test func slowPanDoesNotGrowForever() {
        let values = Dictionary(uniqueKeysWithValues: (0..<6).map { ("p\($0)", Float($0) * 0.4) })
        let photos = (0..<6).map { photo("p\($0)", Double($0)) }
        let groups = Grouper.groups(photos, analyses: analyses(values), settings: settings)
        #expect(ids(groups) == [["p0", "p1"], ["p2", "p3"], ["p4", "p5"]])
    }

    @Test func burstStaysTogetherWithoutAnalysis() {
        let photos = [photo("a", 0, burst: "x"), photo("b", 1, burst: "x"), photo("c", 2)]
        #expect(ids(Grouper.groups(photos, analyses: [:], settings: settings)) == [["a", "b"]])
    }

    @Test func onlyPhotosWithNeighborsAreCandidates() {
        let photos = [photo("a", 0), photo("b", 10), photo("lonely", 500)]
        #expect(Grouper.candidates(photos, maxGap: 30).map(\.id) == ["a", "b"])
        #expect(Grouper.candidates([], maxGap: 30).isEmpty)
    }

    @Test func fingerprintsOfDifferentLengthAreNotComparable() {
        let a = Analysis(fingerprint: [0, 0], score: nil)
        #expect(a.distance(to: Analysis(fingerprint: [3, 4], score: nil)) == 5)
        #expect(a.distance(to: Analysis(fingerprint: [1], score: nil)) == nil)
    }
}
