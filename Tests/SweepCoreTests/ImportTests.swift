import Foundation
import Testing
@testable import SweepCore

@Suite struct ImportTests {
    /// A picture made of waves. `spot` adds a bright square, like something that moved.
    func look(_ seed: Double = 1, light: Int = 0, spot: Int? = nil) throws -> Look {
        var pixels: [UInt8] = []
        for y in 0..<Look.side {
            for x in 0..<Look.side {
                let wave = sin(Double(x) / 9 * seed) + cos(Double(y) / 13 + seed)
                var value = 120 + Int(wave * 50) + light
                if let spot, (spot..<(spot + 12)).contains(x), (40..<52).contains(y) { value = 250 }
                let byte = UInt8(min(max(value, 0), 255))
                pixels += [byte, byte / 2, 255 - byte, 0]
            }
        }
        return try #require(Look(pixels: pixels))
    }

    @Test func looksTellCopiesFromOtherShots() throws {
        let original = try look()
        #expect(original.coarse.count == 256)
        #expect(original.difference(to: original) == 0)
        #expect(original.difference(to: try look(light: 2)) <= ImportMatcher.maxDifference)
        #expect(original.difference(to: try look(2)) > 20)
        // Only a small thing moved: the overall look is the same, the close look is not.
        let a = try look(spot: 30), b = try look(spot: 44)
        #expect(Look.coarseDifference(a.coarse, b.coarse) < ImportMatcher.maxCoarseDifference)
        #expect(a.difference(to: b) > ImportMatcher.maxDifference)
        #expect(Look(pixels: [1, 2, 3]) == nil)
        #expect(Look.coarseDifference([1], [1, 2]) == 255)
    }

    func library(_ id: String, _ width: Int, _ height: Int) -> Photo {
        Photo(id: id, date: Date(timeIntervalSince1970: 0), width: width, height: height)
    }

    @Test func candidatesHaveTheSameShapeAndLook() throws {
        let a = try look(), other = try look(2)
        let known = [
            ImportMatcher.Known(photo: library("other", 4000, 3000), coarse: other.coarse),
            ImportMatcher.Known(photo: library("close", 4000, 3000), coarse: try look(light: 3).coarse),
            ImportMatcher.Known(photo: library("same", 4032, 3024), coarse: a.coarse),
            ImportMatcher.Known(photo: library("upright", 3024, 4032), coarse: a.coarse),
        ]
        #expect(ImportMatcher.candidates(for: a.coarse, width: 1600, height: 1200, in: known).map(\.id) == ["same", "close"])
        #expect(ImportMatcher.candidates(for: a.coarse, width: 1600, height: 1200, in: known, limit: 1).map(\.id) == ["same"])
        #expect(ImportMatcher.candidates(for: a.coarse, width: 0, height: 0, in: known).isEmpty)
    }

    @Test func onlyALargerFileReplacesTheCopy() {
        let small = library("small", 1600, 1200), large = library("large", 4000, 3000)
        #expect(ImportMatcher.finding(pixels: 12_000_000, copies: []) == .new)
        #expect(ImportMatcher.finding(pixels: 12_000_000, copies: [(small, 1)]) == .larger(than: "small"))
        #expect(ImportMatcher.finding(pixels: 12_000_000, copies: [(small, 1), (large, 3)]) == .inLibrary("large"))
        #expect(ImportMatcher.finding(pixels: 1_920_000, copies: [(large, 1), (small, 2)]) == .inLibrary("large"))
        // A few pixels more do not count.
        #expect(ImportMatcher.finding(pixels: 2_000_000, copies: [(small, 1)]) == .inLibrary("small"))
    }

    @Test func videosNeedTheSameLength() {
        #expect(ImportMatcher.sameLength(12.0, 12.2))
        #expect(!ImportMatcher.sameLength(12.0, 12.5))
        #expect(ImportMatcher.sameLength(600, 602))
    }

    @Test func readsDatesFromNames() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        func date(_ name: String) -> String? {
            ImportFile.date(inName: name, calendar: calendar).map { $0.ISO8601Format() }
        }
        #expect(date("IMG-20240131-WA0007.jpg") == "2024-01-31T12:00:00Z")
        #expect(date("00000012-PHOTO-2024-01-31-17-04-33.jpg") == "2024-01-31T17:04:33Z")
        #expect(date("WhatsApp Image 2024-01-31 at 17.04.33.jpeg") == "2024-01-31T17:04:33Z")
        #expect(date("WhatsApp Image 2024-01-31 at 5.04.33 PM (1).jpeg") == "2024-01-31T17:04:33Z")
        #expect(date("WhatsApp Bild 2024-01-31 um 17.04.33.jpeg") == "2024-01-31T17:04:33Z")
        #expect(date("PXL_20240131_170433123.jpg") == "2024-01-31T17:04:33Z")
        #expect(date("IMG_4711.HEIC") == nil)
        #expect(date("IMG-20241341-WA0007.jpg") == nil)
        #expect(date("120240131999.jpg") == nil)
    }

    @Test func livePhotosAreOneItem() {
        func file(_ name: String, _ duration: Double? = nil, _ live: String? = nil) -> ImportFile {
            ImportFile(url: URL(filePath: "/x/\(name)"), width: 4, height: 3, duration: duration, liveID: live)
        }
        let joined = ImportFile.joiningLivePhotos(
            [file("a.heic", nil, "1"), file("a.mov", 2, "1"), file("b.mov", 2, "2"), file("c.mov", 9), file("d.jpg")])
        #expect(joined.map(\.url.lastPathComponent) == ["a.heic", "b.mov", "c.mov", "d.jpg"])
        #expect(joined[0].liveVideo?.lastPathComponent == "a.mov")
        #expect(joined[3].liveVideo == nil)
    }

    @Test func looksSurviveARestart() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "photosweep-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let day = Date(timeIntervalSince1970: 1000.123)
        let a = Photo(id: "a", date: day, modified: day), b = Photo(id: "b", date: day)
        let store = Store(folder: folder, version: "1")
        #expect(store.loadLooks(for: [a]).isEmpty)
        try store.saveLooks(["a": [1, 2], "b": [3], "gone": [4]], for: [a, b])
        #expect(store.loadLooks(for: [a, b, Photo(id: "gone", date: day)]) == ["a": [1, 2], "b": [3]])
        #expect(store.loadLooks(for: [Photo(id: "a", date: day, modified: day.addingTimeInterval(1))]).isEmpty)
        #expect(!store.hasAnalyses)
    }
}
