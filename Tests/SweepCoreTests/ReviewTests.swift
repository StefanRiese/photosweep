import Foundation
import Testing
@testable import SweepCore

@Suite struct ReviewTests {
    func review(_ groups: [[Photo]], scores: [String: Double] = [:]) -> Review {
        var r = Review()
        r.update(groups: groups.map { PhotoGroup(photos: $0) }, analyses: scores.mapValues { Analysis(fingerprint: [], quality: Quality(aesthetics: $0)) })
        return r
    }

    let two = [[photo("a", 0), photo("b", 1), photo("c", 2)], [photo("d", 100), photo("e", 101)]]

    @Test func bestScoreIsKeptAndTheRestSuggestedForDeletion() {
        let r = review(two, scores: ["a": 0.1, "b": 0.9, "c": 0.5])
        #expect(r.isBest("b"))
        #expect(["a", "b", "c"].map(r.mark) == [.delete, .keep, .delete])
    }

    @Test func favoritesAndEditedPhotosAreKept() {
        let r = review([[photo("a", 0), photo("b", 1, favorite: true), photo("c", 2, edited: true)]],
                       scores: ["a": 1, "b": 0, "c": 0])
        #expect(r.isBest("b"))
        #expect(["a", "b", "c"].map(r.mark) == [.delete, .keep, .keep])
    }

    @Test func onlyConfirmedGroupsCount() {
        var r = review(two)
        #expect(r.confirmedDeletions.isEmpty)
        r.setState(.confirmed, for: "a")
        #expect(r.confirmedDeletions == ["b", "c"])
        r.setState(.skipped, for: "d")
        #expect(r.confirmedDeletions == ["b", "c"])
        #expect(r.openCount == 0)
    }

    @Test func changingAMarkReopensTheGroup() {
        var r = review(two)
        r.setState(.confirmed, for: "a")
        r.toggle("b")
        #expect(r.mark("b") == .keep)
        #expect(r.state("a") == .open)
        #expect(r.confirmedDeletions.isEmpty)
    }

    @Test func anyNumberCanBeKept() {
        var r = review(two)
        r.setMark(.delete, for: ["a", "b", "c"])
        #expect(r.count(.keep, in: r.groups[0]) == 0)
        r.setMark(.keep, for: ["a", "b", "c"])
        #expect(r.count(.keep, in: r.groups[0]) == 3)
    }

    @Test func splitAndMerge() {
        var r = review([[photo("a", 0), photo("b", 1), photo("c", 2), photo("d", 3)]])
        r.split(at: "a")
        #expect(ids(r.groups) == [["a", "b", "c", "d"]])
        r.split(at: "c")
        #expect(ids(r.groups) == [["a", "b"], ["c", "d"]])
        #expect(r.mark("c") == .keep)
        r.mergeWithNext("a")
        #expect(ids(r.groups) == [["a", "b", "c", "d"]])
        r.split(at: "d")
        #expect(ids(r.groups) == [["a", "b", "c"]])
        r.mergeWithNext("a")
        #expect(ids(r.groups) == [["a", "b", "c"]])
    }

    @Test func splittingAPairRemovesIt() {
        var r = review([[photo("a", 0), photo("b", 1)]])
        r.setMark(.delete, for: ["b"])
        r.setState(.confirmed, for: "a")
        r.split(at: "b")
        #expect(r.groups.isEmpty)
        #expect(r.confirmedDeletions.isEmpty)
    }

    @Test func regroupingKeepsManualMarksAndUnchangedStates() {
        var r = review(two)
        r.setMark(.keep, for: ["c"])
        r.setState(.confirmed, for: "a")
        r.setState(.confirmed, for: "d")
        r.update(groups: [PhotoGroup(photos: Array(two[0].prefix(2))), PhotoGroup(photos: two[1])], analyses: [:])
        #expect(r.state("a") == .open)
        #expect(r.state("d") == .confirmed)
        r.update(groups: two.map { PhotoGroup(photos: $0) }, analyses: [:])
        #expect(r.mark("c") == .keep)
    }

    @Test func oldDecisionsDoNotReturnAfterAMarkChanged() {
        var r = review(two)
        r.setState(.confirmed, for: "a")
        r.update(groups: [PhotoGroup(photos: Array(two[0].suffix(2)))], analyses: [:])
        r.toggle("c")
        r.update(groups: two.map { PhotoGroup(photos: $0) }, analyses: [:])
        #expect(r.state("a") == .open)
    }

    @Test func confirmedMarksDoNotFollowNewSuggestions() {
        var r = review(two, scores: ["a": 1])
        r.setState(.confirmed, for: "a")
        r.update(groups: two.map { PhotoGroup(photos: $0) }, analyses: ["c": Analysis(fingerprint: [], quality: Quality(aesthetics: 1))])
        #expect(r.confirmedDeletions == ["b", "c"])
    }

    @Test func afterCleanupTheRestIsCleaned() {
        var r = review(two)
        r.setMark(.keep, for: ["b", "c"])
        r.setMark(.delete, for: ["a"])
        r.setState(.confirmed, for: "a")
        r.setState(.confirmed, for: "d")
        #expect(r.confirmedDeletions == ["a", "e"])
        r.remove(["a", "e"])
        #expect(ids(r.groups) == [["b", "c"]])
        #expect(r.state("b") == .cleaned)
        #expect(r.confirmedDeletions.isEmpty)

        // The same after a restart, when the groups are found again.
        var again = Review(choices: r.choices)
        again.update(groups: [PhotoGroup(photos: Array(two[0].suffix(2)))], analyses: [:])
        #expect(again.state("b") == .cleaned)
        #expect(again.confirmedDeletions.isEmpty)
        // Changing a mark brings it back.
        again.setMark(.delete, for: ["b"])
        #expect(again.state("b") == .open)
    }

    @Test func choicesOfOlderVersionsShowWhatWasCleaned() throws {
        // Saved by 0.4.3: a is cleaned, d still has something to delete, f was skipped.
        let old = """
            {"marks":{"a":"keep","b":"keep","d":"keep","e":"delete"},"decisions":{
            "a":{"state":"confirmed","photoIDs":["a","b"]},"d":{"state":"confirmed","photoIDs":["d","e"]},
            "f":{"state":"skipped","photoIDs":["f","g"]}}}
            """
        let groups = [["a", "b"], ["d", "e"], ["f", "g"]].map { PhotoGroup(photos: $0.map { photo($0, 0) }) }
        var r = Review(choices: try JSONDecoder().decode(Review.Choices.self, from: Data(old.utf8)))
        r.update(groups: groups, analyses: [:])
        #expect(["a", "d", "f"].map(r.state) == [.cleaned, .confirmed, .skipped])
        #expect(r.confirmedDeletions == ["e"])

        // Only once: a stack of which everything is kept stays with the decided ones until the next cleanup.
        r.setMark(.keep, for: ["e"])
        r.setState(.confirmed, for: "d")
        var again = Review(choices: try JSONDecoder().decode(Review.Choices.self, from: JSONEncoder().encode(r.choices)))
        again.update(groups: groups, analyses: [:])
        #expect(again.state("d") == .confirmed)
    }
}
