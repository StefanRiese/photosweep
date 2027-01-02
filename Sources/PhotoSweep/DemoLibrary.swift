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
        let screenshots = (0..<5).map { i in
            Photo(id: "s-\(i)", date: start.addingTimeInterval(Double(i) * 7200 - 86400),
                  width: 1290, height: 2796, isScreenshot: true)
        }
        return screenshots + (0..<Self.scenes).flatMap { scene in
            (0..<Self.shotsPerScene[scene]).map { shot in
                Photo(
                    id: "\(scene)-\(shot)",
                    date: start.addingTimeInterval(Double(scene * 3600 + shot * 3)),
                    width: scene == 3 || scene == 4 ? 1024 : 4032, height: scene == 3 || scene == 4 ? 768 : 3024,
                    isFavorite: scene == 2 && shot == 4, isEdited: scene == 0 && shot == 1)
            }
        }
    }

    func image(_ id: String, maxPixels: Int, download: Bool) async -> CGImage? {
        if id.hasPrefix("s-") { return Self.drawScreen(Int(id.dropFirst(2)) ?? 0, height: min(maxPixels, 1600)) }
        let parts = id.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return Self.draw(scene: parts[0], shot: parts[1], width: min(maxPixels, 1600))
    }

    func fileSizes(_ ids: [String]) async -> [String: Int64] {
        Dictionary(ids.map { ($0, 3_500_000) }, uniquingKeysWith: { a, _ in a })
    }

    func videos() async -> [Photo] { [] }
    func frames(_ id: String, at parts: [Double]) async -> [CGImage] { [] }
    /// Only pretends.
    func add(_ file: ImportFile, insteadOf smaller: Photo?) async throws {}

    /// Only pretends: a rescan brings the pictures back.
    func delete(_ ids: [String]) async throws -> Bool { true }

    /// Something like a list on a phone.
    static func drawScreen(_ number: Int, height: Int) -> CGImage? {
        let width = height * 1290 / 2796
        guard let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let w = Double(width), h = Double(height)
        func fill(_ gray: Double, _ x: Double, _ y: Double, _ width: Double, _ height: Double) {
            c.setFillColor(CGColor(srgbRed: gray, green: gray, blue: min(gray + 0.03, 1), alpha: 1))
            c.fill(CGRect(x: x * w, y: (1 - y - height) * h, width: width * w, height: height * h))
        }
        fill(0.95, 0, 0, 1, 1)
        fill(0.2, 0.06, 0.07, 0.5, 0.03)
        for row in 0..<9 {
            let y = 0.14 + Double(row) * 0.09
            fill(1, 0.04, y, 0.92, 0.075)
            fill(0.55 + 0.05 * Double((row + number) % 6), 0.08, y + 0.015, 0.1, 0.045)
            fill(0.35, 0.24, y + 0.018, 0.3 + 0.05 * Double((row * 3 + number) % 7), 0.012)
            fill(0.7, 0.24, y + 0.043, 0.25 + 0.06 * Double((row + number * 2) % 6), 0.01)
        }
        return c.makeImage()
    }

    /// A landscape that depends on the scene. Each shot is framed slightly differently.
    static func draw(scene: Int, shot: Int, width: Int) -> CGImage? {
        let height = width * 3 / 4
        guard let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let w = Double(width), h = Double(height)
        let skies: [(top: Int, bottom: Int, land: Int)] = [
            (0x3A7BD5, 0xBFE3F5, 0x2F6B4F), (0xF2709C, 0xFFD194, 0x4A3B66), (0x0F2C59, 0x5B86B8, 0x101B2D),
            (0x56A8E8, 0xE9F5FB, 0x5C7F3A), (0xE8743B, 0xFBE3B0, 0x6B3A2A), (0x6A85B6, 0xDDE5F2, 0x3D5570),
            (0x2B9EB3, 0xD7F3E3, 0x1F5F6B), (0x8E5BA6, 0xF7C5CC, 0x3B2C54),
        ]
        let look = skies[scene % skies.count]
        func color(_ hex: Int, light: Double = 0) -> CGColor {
            func part(_ shift: Int) -> Double {
                let value = Double(hex >> shift & 255) / 255
                return value + (1 - value) * light
            }
            return CGColor(srgbRed: part(16), green: part(8), blue: part(0), alpha: 1)
        }
        let gradient = CGGradient(
            colorsSpace: nil, colors: [color(look.bottom), color(look.top)] as CFArray, locations: nil)!
        c.drawLinearGradient(gradient, start: CGPoint(x: 0, y: h * 0.3), end: CGPoint(x: 0, y: h),
                             options: [.drawsBeforeStartLocation])
        let shift = Double(shot % 5) * 0.012
        let seed = Double(scene) * 1.7
        let sun = CGPoint(x: (0.2 + 0.6 * abs(sin(seed + 1)) + shift) * w, y: (0.68 + 0.12 * cos(seed)) * h)
        c.setFillColor(color(0xFFF6DC))
        c.fillEllipse(in: CGRect(x: sun.x - w * 0.045, y: sun.y - w * 0.045, width: w * 0.09, height: w * 0.09))
        // Three ridges, from far and pale to near and dark.
        for layer in 0..<3 {
            let depth = Double(layer)
            func ridge(_ x: Double) -> Double {
                let u = x - shift
                let hills = sin(u * (5 + depth * 2) + seed * (depth + 1)) * 0.07
                    + sin(u * (13 + depth * 5) + seed) * 0.03 + sin(u * 41 + seed * 3) * 0.006
                return 0.46 - depth * 0.14 + hills
            }
            c.setFillColor(color(look.land, light: 0.5 - depth * 0.25))
            c.move(to: .zero)
            for step in 0...200 {
                let x = Double(step) / 200
                c.addLine(to: CGPoint(x: x * w, y: ridge(x) * h))
            }
            c.addLine(to: CGPoint(x: w, y: 0))
            c.fillPath()
            guard layer == 2 else { continue }
            for tree in 0..<26 {
                let x = (Double(tree) + 0.6 * sin(Double(tree * 7) + seed)) / 25 + shift
                let base = ridge(x) - 0.01, size = 0.05 + 0.03 * abs(sin(Double(tree * 3) + seed))
                c.move(to: CGPoint(x: (x - size * 0.22) * w, y: base * h))
                c.addLine(to: CGPoint(x: x * w, y: (base + size * 1.5) * h))
                c.addLine(to: CGPoint(x: (x + size * 0.22) * w, y: base * h))
                c.fillPath()
            }
        }
        return c.makeImage()
    }
}
