#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// What was measured to find the best shot. Everything is optional, because not every photo gives every value.
public struct Quality: Codable, Equatable, Sendable {
    public struct Face: Codable, Equatable, Sendable {
        /// Height as a part of the photo's height.
        public var height: Double
        /// Vision's rating of sharpness, light, pose and expression, from 0 to 1.
        public var capture: Double
        /// Height of the eyes compared with their width. Around 0.3 for open eyes, much less for closed ones.
        public var eyeOpening: Double?

        public init(height: Double, capture: Double, eyeOpening: Double? = nil) {
            self.height = height
            self.capture = capture
            self.eyeOpening = eyeOpening
        }
    }

    /// Apple's overall rating, from -1 to 1.
    public var aesthetics: Double?
    /// Strength of the fine detail. Only comparable between photos of the same scene.
    public var sharpness: Double?
    /// The same, but only for the person or thing in front. A blurred background does not count against it.
    public var subjectSharpness: Double?
    public var faces: [Face]

    public init(aesthetics: Double? = nil, sharpness: Double? = nil, subjectSharpness: Double? = nil,
                faces: [Face] = []) {
        self.aesthetics = aesthetics
        self.sharpness = sharpness
        self.subjectSharpness = subjectSharpness
        self.faces = faces
    }

    // MARK: Comparing the shots of a stack

    static let openEyes = 0.25
    /// Smaller faces than this part of the largest one in the stack are people in the background.
    static let backgroundFace = 0.4

    /// Rates every shot of one stack against the others. Higher is better.
    static func rate(_ shots: [Quality]) -> [Double] {
        // The subject only counts if it was found in every shot, otherwise different things would be compared.
        let measured = shots.filter { $0.sharpness != nil }
        let bySubject = !measured.isEmpty && measured.allSatisfy { $0.subjectSharpness != nil }
        let values = shots.map { bySubject ? $0.subjectSharpness : $0.sharpness }
        let sharpest = values.compactMap { $0 }.max() ?? 0
        let relative = values.map { value in sharpest > 0 ? value.map { $0 / sharpest } : nil }
        let largestFace = shots.flatMap(\.faces).map(\.height).max() ?? 0
        let people = shots.map { $0.faces.filter { $0.height >= largestFace * backgroundFace } }
        let mostPeople = people.map(\.count).max() ?? 0

        let aesthetics = filled(shots.map(\.aesthetics))
        let sharpness = filled(relative)
        return shots.indices.map { i in
            var rating = aesthetics[i] + 0.6 * sharpness[i]
            if mostPeople > 0 {
                // Divided by the most people in any shot, so that a missing or turned away face counts against it.
                let faces = people[i].reduce(0) { sum, face in
                    let eyes = face.eyeOpening.map { min($0 / openEyes, 1) } ?? 1
                    return sum + 1.5 * face.capture + eyes
                }
                rating += faces / Double(mostPeople)
            }
            return rating
        }
    }

    /// A missing value counts as average, so it neither helps nor hurts.
    private static func filled(_ values: [Double?]) -> [Double] {
        let known = values.compactMap { $0 }
        let average = known.isEmpty ? 0 : known.reduce(0, +) / Double(known.count)
        return values.map { $0 ?? average }
    }

    // MARK: Measuring

    /// Strength of the edges in a gray image, one byte per pixel without padding.
    /// With a mask only the pixels count that are not 0 in it. Nil if these are too few to say something.
    public static func sharpness(gray: [UInt8], width: Int, height: Int, mask: [UInt8]? = nil) -> Double? {
        guard width > 2, height > 2, gray.count == width * height, mask.map({ $0.count == gray.count }) ?? true
        else { return nil }
        var sum = 0, squares = 0, pixels = 0
        gray.withUnsafeBufferPointer { p in
            for y in 1..<(height - 1) {
                for i in (y * width + 1)..<(y * width + width - 1) {
                    if let mask, mask[i] == 0 { continue }
                    pixels += 1
                    let edge = 4 * Int(p[i]) - Int(p[i - 1]) - Int(p[i + 1]) - Int(p[i - width]) - Int(p[i + width])
                    sum += edge
                    squares += edge * edge
                }
            }
        }
        guard pixels > 0, pixels * 100 >= (width - 2) * (height - 2) else { return nil }
        let count = Double(pixels)
        let mean = Double(sum) / count
        return (Double(squares) / count - mean * mean).squareRoot()
    }

    /// Height of an eye compared with its width, also if the head is tilted. The points outline the eye.
    public static func eyeOpening(_ points: [CGPoint]) -> Double? {
        var corners: (CGPoint, CGPoint)?
        var width = 0.0
        for (i, a) in points.enumerated() {
            for b in points[(i + 1)...] {
                let distance = ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
                if distance > width { width = distance; corners = (a, b) }
            }
        }
        guard points.count >= 4, let (a, b) = corners else { return nil }
        // Distance of every point from the line between the corners, above and below it.
        let sides = points.map { ((b.x - a.x) * ($0.y - a.y) - (b.y - a.y) * ($0.x - a.x)) / width }
        return (sides.max()! - sides.min()!) / width
    }
}
