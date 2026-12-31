#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
import Testing
@testable import SweepCore

@Suite struct QualityTests {
    func best(_ shots: [Quality]) -> Int {
        let ratings = Quality.rate(shots)
        return ratings.firstIndex(of: ratings.max()!)!
    }

    func face(_ capture: Double = 0.5, eyes: Double? = 0.3, height: Double = 0.3) -> Quality.Face {
        .init(height: height, capture: capture, eyeOpening: eyes)
    }

    @Test func sharperShotWins() {
        #expect(best([Quality(aesthetics: 0.2, sharpness: 5), Quality(aesthetics: 0.2, sharpness: 12)]) == 1)
    }

    @Test func subjectCountsMoreThanTheBackground() {
        // The first shot is sharp in the background, the second one on the person.
        #expect(best([Quality(sharpness: 20, subjectSharpness: 3), Quality(sharpness: 8, subjectSharpness: 9)]) == 1)
        // Not found in every shot: the whole picture is compared.
        #expect(best([Quality(sharpness: 20, subjectSharpness: 3), Quality(sharpness: 8)]) == 0)
    }

    @Test func maskLimitsTheSharpness() throws {
        // Left half with stripes, right half flat.
        let gray = (0..<400).map { i in i % 20 < 10 ? UInt8(i % 2 * 200) : 100 }
        let left = (0..<400).map { UInt8($0 % 20 < 9 ? 255 : 0) }, right = left.map { 255 - $0 }
        let whole = try #require(Quality.sharpness(gray: gray, width: 20, height: 20))
        #expect(try #require(Quality.sharpness(gray: gray, width: 20, height: 20, mask: left)) > whole)
        #expect(try #require(Quality.sharpness(gray: gray, width: 20, height: 20, mask: right)) < whole)
        #expect(Quality.sharpness(gray: gray, width: 20, height: 20, mask: Array(repeating: 0, count: 400)) == nil)
        #expect(Quality.sharpness(gray: gray, width: 20, height: 20, mask: [1]) == nil)
    }

    @Test func openEyesBeatASlightlySharperShot() {
        #expect(best([Quality(aesthetics: 0.3, sharpness: 11, faces: [face(eyes: 0.05)]),
                      Quality(aesthetics: 0.2, sharpness: 10, faces: [face(eyes: 0.3)])]) == 1)
    }

    @Test func oneClosedPairInAGroupPhotoCounts() {
        #expect(best([Quality(faces: [face(), face(), face(eyes: 0.05)]),
                      Quality(faces: [face(), face(), face()])]) == 1)
    }

    @Test func missingFaceCountsAgainstAShot() {
        #expect(best([Quality(faces: [face()]), Quality(faces: [face(), face()])]) == 1)
    }

    @Test func peopleInTheBackgroundDoNotCount() {
        let ratings = Quality.rate([Quality(faces: [face(), face(0.1, eyes: 0, height: 0.03)]),
                                    Quality(faces: [face()])])
        #expect(ratings[0] == ratings[1])
    }

    @Test func missingValuesAreNeutral() {
        #expect(Quality.rate([Quality(), Quality()]) == [0, 0])
        let ratings = Quality.rate([Quality(aesthetics: 0), Quality(), Quality(aesthetics: 1)])
        #expect(ratings[0] < ratings[1] && ratings[1] < ratings[2])
    }

    @Test func blurLowersTheSharpness() throws {
        let hard = (0..<400).map { UInt8(($0 % 20) / 5 % 2 * 200) }
        let soft = (0..<400).map { UInt8(100 + 40 * sin(Double($0 % 20) / 5 * .pi)) }
        let a = try #require(Quality.sharpness(gray: hard, width: 20, height: 20))
        let b = try #require(Quality.sharpness(gray: soft, width: 20, height: 20))
        #expect(a > 2 * b)
        #expect(Quality.sharpness(gray: Array(repeating: 9, count: 400), width: 20, height: 20) == 0)
        #expect(Quality.sharpness(gray: hard, width: 21, height: 20) == nil)
    }

    @Test func eyeOpeningIgnoresTheTiltOfTheHead() throws {
        let eye = [(0.0, 0.0), (3, 1.5), (7, 1.5), (10, 0), (7, -1.5), (3, -1.5)]
        for angle in [0.0, 0.5, 2] {
            let turned = eye.map { CGPoint(x: $0.0 * cos(angle) - $0.1 * sin(angle), y: $0.0 * sin(angle) + $0.1 * cos(angle)) }
            let opening = try #require(Quality.eyeOpening(turned))
            #expect(abs(opening - 0.3) < 0.001)
        }
        #expect(Quality.eyeOpening([.zero]) == nil)
    }
}
