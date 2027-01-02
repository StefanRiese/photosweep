import Foundation
import Testing
@testable import SweepCore

@Suite struct SuggestionTests {
    /// Position on a line and aesthetics for each shot.
    func suggest(_ shots: [(Float, Double)], variety: Double? = 0.35) -> Suggestion {
        let photos = shots.indices.map { photo("p\($0)", Double($0)) }
        let analyses = Dictionary(uniqueKeysWithValues: shots.enumerated().map { i, shot in
            ("p\(i)", Analysis(fingerprint: [shot.0], quality: Quality(aesthetics: shot.1)))
        })
        return Suggestion.make(for: PhotoGroup(photos: photos), analyses: analyses, varietyDistance: variety)
    }

    @Test func oneBetterShotIsClear() {
        #expect(suggest([(0, 0.1), (0.2, 0.8), (0.3, 0.2)]) == Suggestion(keepers: ["p1"], isClear: true))
    }

    @Test func similarRatingsAreACloseCallUnlessTheShotsLookTheSame() {
        #expect(!suggest([(0, 0.5), (0.3, 0.6)]).isClear)
        #expect(suggest([(0, 0.5), (0.05, 0.6)]).isClear)
    }

    @Test func differentShotsAreBothKept() {
        let shots: [(Float, Double)] = [(0, 0.9), (0.1, 0.5), (0.45, 0.8), (0.5, 0.4)]
        #expect(suggest(shots) == Suggestion(keepers: ["p0", "p2"], isClear: true))
        #expect(suggest(shots, variety: nil).keepers == ["p0"])
    }

    @Test func badOrOneOfTwoShotsIsNotKeptForVariety() {
        #expect(suggest([(0, 0.9), (0.1, 0.8), (0.5, 0.1)]).keepers == ["p0"])
        #expect(suggest([(0, 0.9), (0.45, 0.8)]).keepers == ["p0"])
    }

    @Test func atMostThreeAreKept() {
        #expect(suggest((0..<6).map { (Float($0), 0.5) }).keepers == ["p0", "p1", "p2"])
    }

    @Test func withoutAnalysisNothingIsClear() {
        let group = PhotoGroup(photos: [photo("a", 0), photo("b", 1), photo("c", 2)])
        #expect(Suggestion.make(for: group, analyses: [:], varietyDistance: 0.3)
                == Suggestion(keepers: ["a"], isClear: false))
    }

    @Test func worseFavoriteIsKeptButNotClear() {
        let group = PhotoGroup(photos: [photo("a", 0, favorite: true), photo("b", 1)])
        let analyses = ["a": Analysis(fingerprint: [0], quality: Quality(aesthetics: 0)),
                        "b": Analysis(fingerprint: [0.3], quality: Quality(aesthetics: 1))]
        #expect(Suggestion.make(for: group, analyses: analyses, varietyDistance: nil)
                == Suggestion(keepers: ["a"], isClear: false))
    }
}

@Suite struct ClutterTests {
    let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    let day = 86400.0

    func shot(_ id: String, _ time: Double, screenshot: Bool = false) -> Photo {
        Photo(id: id, date: Date(timeIntervalSince1970: time), isScreenshot: screenshot)
    }

    @Test func groupsByTopicAndMonth() {
        let photos = [shot("s1", 0, screenshot: true), shot("r1", day), shot("s2", 2 * day, screenshot: true),
                      shot("s3", 40 * day, screenshot: true), shot("other", 3 * day)]
        let analyses = ["r1": Analysis(fingerprint: [], topic: .receipt), "other": Analysis(fingerprint: [])]
        let groups = Grouper.clutter(photos, analyses: analyses, sequences: [], calendar: utc)
        #expect(ids(groups) == [["s1", "s2"], ["r1"], ["s3"]])
        #expect(groups.map(\.topic) == [.screenshot, .receipt, .screenshot])
    }

    @Test func aPhotoIsInOneGroupOnly() {
        let photos = [shot("a", 0), shot("b", 1), shot("s1", 2, screenshot: true), shot("s2", 3, screenshot: true)]
        let analyses = Dictionary(uniqueKeysWithValues: photos.map {
            ($0.id, Analysis(fingerprint: [0], topic: .document))
        })
        let sequences = Grouper.groups(photos, analyses: analyses, settings: GroupingSettings())
        #expect(ids(sequences) == [["a", "b"]])
        #expect(ids(Grouper.clutter(photos, analyses: analyses, sequences: sequences, calendar: utc)) == [["s1", "s2"]])
        #expect(Grouper.candidates(photos, maxGap: 30).map(\.id) == ["a", "b"])
    }

    @Test func clutterIsKeptUnlessMarked() {
        var r = Review()
        let sequence = PhotoGroup(photos: [shot("a", 0), shot("b", 1)])
        let clutter = PhotoGroup(photos: [shot("s1", 9), shot("s2", 10), shot("s3", 11)], topic: .screenshot)
        r.update(groups: [sequence, clutter], analyses: [:])
        #expect(["s1", "s2", "s3"].map(r.mark) == [.keep, .keep, .keep])
        #expect(!r.isClear("s1") && !r.isBest("s1"))
        #expect(!r.canMerge("a") && !r.canMerge("s1"))

        r.setMark(.delete, for: ["s1", "s2"])
        r.setState(.confirmed, for: "s1")
        #expect(r.confirmedDeletions == ["s1", "s2"])
        r.remove(["s1", "s2"])
        #expect(ids(r.groups) == [["a", "b"], ["s3"]])
        #expect(r.groups[1].topic == .screenshot)
        #expect(r.state("s3") == .cleaned)
    }

    @Test func filterSeparatesClutterAndCertainty() {
        var r = Review()
        let clear = PhotoGroup(photos: [shot("a", 0), shot("b", 1)])
        let close = PhotoGroup(photos: [shot("c", 100), shot("d", 101)])
        let screens = PhotoGroup(photos: [shot("s", 200)], topic: .screenshot)
        let receipts = PhotoGroup(photos: [shot("r", 300)], topic: .receipt)
        r.update(groups: [clear, close, screens, receipts], analyses: [
            "a": Analysis(fingerprint: [0]), "b": Analysis(fingerprint: [0]),
        ])
        var filter = GroupFilter()
        filter.order = .oldest
        func shown() -> [String] { filter.apply(to: r, calendar: utc).map(\.id) }
        #expect(shown() == ["a", "c"])
        filter.certainty = .clear
        #expect(shown() == ["a"])
        filter.certainty = .close
        #expect(shown() == ["c"])
        filter.category = .clutter
        filter.minPhotos = 5
        #expect(shown() == ["s", "r"])
        filter.topic = .receipt
        #expect(shown() == ["r"] && filter.isNarrowed)
        filter.reset()
        #expect(shown().count == 2 && !filter.isNarrowed && filter.category == .clutter)
    }

    @Test func settingsOfOlderVersionsAreRead() throws {
        let filter = try JSONDecoder().decode(
            GroupFilter.self, from: Data(#"{"status":"all","minPhotos":5,"order":"oldest"}"#.utf8))
        #expect(filter.minPhotos == 5 && filter.status == .toReview && filter.category == .sequences)
        let settings = try JSONDecoder().decode(
            GroupingSettings.self, from: Data(#"{"maxGap":60,"maxDistance":0.4}"#.utf8))
        #expect(settings == GroupingSettings(maxGap: 60, maxDistance: 0.4))
    }
}
