import CoreGraphics
import Foundation
import SweepCore

/// Generated pictures, to try the app without a photo library: start it with `--demo`.
struct DemoLibrary: PhotoSource {
    private static let scenes = 8
    private static let shotsPerScene = [6, 3, 9, 2, 5, 14, 4, 7]

    func requestAccess() async -> Bool { true }

    func photos() async -> [Photo] {
        let start = Date(timeIntervalSince1970: 1_780_000_000)
        return (0..<Self.scenes).flatMap { scene in
            (0..<Self.shotsPerScene[scene]).map { shot in
                Photo(
                    id: "\(scene)-\(shot)",
                    date: start.addingTimeInterval(Double(scene * 3600 + shot * 3)),
                    width: 4032, height: 3024,
                    isFavorite: scene == 2 && shot == 4, isEdited: scene == 0 && shot == 1)
            }
        }
    }

    func image(_ id: String, maxPixels: Int, download: Bool) async -> CGImage? {
        let parts = id.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return Self.draw(scene: parts[0], shot: parts[1], width: min(maxPixels, 1600))
    }

    func fileSizes(_ ids: [String]) async -> [String: Int64] {
        Dictionary(ids.map { ($0, 3_500_000) }, uniquingKeysWith: { a, _ in a })
    }

    /// Only pretends: a rescan brings the pictures back.
    func delete(_ ids: [String]) async throws -> Bool { true }

    /// A landscape whose colors and shapes depend on the scene. Each shot is framed slightly differently.
    static func draw(scene: Int, shot: Int, width: Int) -> CGImage? {
        let height = width * 3 / 4
        guard let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let w = Double(width), h = Double(height)
        let hue = Double(scene) / Double(scenes)
        func fill(_ hue: Double, _ brightness: Double) {
            let angle = hue * 2 * .pi
            c.setFillColor(red: brightness * (0.6 + 0.4 * cos(angle)),
                           green: brightness * (0.6 + 0.4 * cos(angle - 2.1)),
                           blue: brightness * (0.6 + 0.4 * cos(angle + 2.1)), alpha: 1)
        }
        fill(hue, 0.95)
        c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let shift = Double(shot % 5) * 0.012 * w
        for i in 0..<(3 + scene) {
            fill(hue + 0.3 + Double(i) * 0.07, 0.35 + 0.08 * Double(i % 6))
            let x = Double((i * 37 + scene * 23) % 100) / 100 * w + shift
            let size = w * (0.12 + 0.03 * Double((i + scene) % 5))
            let box = CGRect(x: x - size / 2, y: h * 0.1 + Double(i % 3) * h * 0.18, width: size, height: size)
            if (scene + i) % 2 == 0 { c.fillEllipse(in: box) } else { c.fill(box) }
        }
        return c.makeImage()
    }
}
