import Foundation
import Testing
@testable import SweepCore

@Suite struct FilterTests {
    let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// 1970: 5 photos, 1971: 2 photos, 1972: 7 photos
    var review: Review {
        let year = 366.0 * 86400
        let groups = [("a", 5, 0.0), ("b", 2, year), ("c", 7, 2 * year)].map { name, count, start in
            PhotoGroup(photos: (0..<count).map { photo("\(name)\($0)", start + Double($0)) })
        }
        var r = Review()
        r.update(groups: groups, analyses: [:])
        return r
    }

    func shown(_ change: (inout GroupFilter) -> Void, _ r: Review? = nil) -> [String] {
        var filter = GroupFilter()
        change(&filter)
        return filter.apply(to: r ?? review, calendar: utc).map(\.id)
    }

    @Test func minimumIsInclusive() {
        #expect(shown { _ in } == ["c0", "b0", "a0"])
        #expect(shown { $0.minPhotos = 5 } == ["c0", "a0"])
        #expect(shown { $0.minPhotos = 6 } == ["c0"])
        #expect(shown { $0.minPhotos = 8 } == [])
    }

    @Test func yearAndOrder() {
        #expect(GroupFilter.years(in: review, calendar: utc) == [1972, 1971, 1970])
        #expect(shown { $0.year = 1971 } == ["b0"])
        #expect(shown { $0.order = .oldest } == ["a0", "b0", "c0"])
        #expect(shown { $0.order = .mostPhotos } == ["c0", "a0", "b0"])
    }

    @Test func status() {
        var r = review
        r.setState(.confirmed, for: "a0")
        r.setState(.skipped, for: "b0")
        #expect(shown({ _ in }, r) == ["c0"])
        #expect(shown({ $0.status = .decided }, r) == ["b0", "a0"])
        #expect(shown({ $0.status = .cleaned }, r) == [])
        // After cleaning up, the confirmed group moves on. The skipped one was not touched.
        r.setMark(.keep, for: ["a0", "a1"])
        r.setState(.confirmed, for: "a0")
        r.remove(Set(r.confirmedDeletions))
        #expect(shown({ $0.status = .decided }, r) == ["b0"])
        #expect(shown({ $0.status = .cleaned }, r) == ["a0"])
        #expect(shown({ _ in }, r) == ["c0"])
    }

    @Test func hiddenGroupsStayConfirmed() {
        var r = review
        r.setState(.confirmed, for: "b0")
        #expect(shown({ $0.minPhotos = 5; $0.status = .decided }, r) == [])
        #expect(r.confirmedDeletions == ["b1"])
    }
}

@Suite struct StoreTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "photosweep-\(UUID().uuidString)")

    @Test func analysesSurviveARestart() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let day = Date(timeIntervalSince1970: 1000.123)
        let a = Photo(id: "a", date: day, modified: day)
        let b = Photo(id: "b", date: day)
        let store = Store(folder: folder, version: "1")
        #expect(!store.hasAnalyses)
        #expect(store.loadAnalyses(for: [a]).isEmpty)
        try store.save(["a": Analysis(fingerprint: [0.1, -2.5], quality: Quality(aesthetics: 0.7, faces: [.init(height: 0.2, capture: 0.5)])),
                        "b": Analysis(fingerprint: [1]),
                        "gone": Analysis(fingerprint: [1])], for: [a, b])
        #expect(store.hasAnalyses)
        let loaded = store.loadAnalyses(for: [a, b, Photo(id: "gone", date: day)])
        #expect(loaded.count == 2)
        #expect(loaded["a"]?.fingerprint == [0.1, -2.5])
        #expect(loaded["a"]?.quality == Quality(aesthetics: 0.7, faces: [.init(height: 0.2, capture: 0.5)]))
        #expect(loaded["b"]?.quality == Quality())

        let edited = Photo(id: "a", date: day, modified: day.addingTimeInterval(1))
        #expect(store.loadAnalyses(for: [edited]).isEmpty)
        #expect(Store(folder: folder, version: "2").loadAnalyses(for: [a]).isEmpty)
    }

    @Test func choicesSurviveARestart() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let groups = [PhotoGroup(photos: [photo("a", 0), photo("b", 1), photo("c", 2)])]
        var before = Review()
        before.update(groups: groups, analyses: [:])
        before.setMark(.keep, for: ["c"])
        before.setState(.confirmed, for: "a")
        let store = Store(folder: folder, version: "1")
        #expect(store.loadChoices() == nil)
        try store.save(before.choices)

        var after = Review(choices: try #require(store.loadChoices()))
        after.update(groups: groups, analyses: [:])
        #expect(after.state("a") == .confirmed)
        #expect(after.confirmedDeletions == ["b"])
    }
}
