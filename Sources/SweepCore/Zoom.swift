#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// Magnification and position in a photo. Independent of the size on screen, so that photos side by side can share it.
public struct Zoom: Equatable, Sendable {
    public static let maxScale = 10.0

    /// 1 shows the whole photo.
    public private(set) var scale = 1.0
    /// The point of the photo in the middle of the view, from 0 to 1 in both directions.
    private var center = CGPoint(x: 0.5, y: 0.5)

    public init() {}

    public var isZoomed: Bool { scale > 1 }

    /// The view, and the size of the photo when it just fits into it.
    public struct Frame: Equatable, Sendable {
        let view: CGSize
        let fitted: CGSize

        public init(view: CGSize, photoWidth: Int, photoHeight: Int) {
            self.view = view
            guard photoWidth > 0, photoHeight > 0 else { fitted = view; return }
            let factor = min(view.width / Double(photoWidth), view.height / Double(photoHeight))
            fitted = CGSize(width: Double(photoWidth) * factor, height: Double(photoHeight) * factor)
        }
    }

    /// How far the magnified photo is moved from the middle of the view.
    public func offset(in frame: Frame) -> CGSize {
        let c = clamped(center, in: frame)
        return CGSize(width: (0.5 - c.x) * frame.fitted.width * scale,
                      height: (0.5 - c.y) * frame.fitted.height * scale)
    }

    /// Keeps the middle where it is.
    public mutating func multiply(by factor: Double) {
        scale = min(max(scale * factor, 1), Self.maxScale)
        if scale == 1 { center = CGPoint(x: 0.5, y: 0.5) }
    }

    /// Keeps the part of the photo at this point of the view where it is.
    public mutating func multiply(by factor: Double, at point: CGPoint, in frame: Frame) {
        guard frame.fitted.width > 0, frame.fitted.height > 0 else { return }
        let dx = (point.x - frame.view.width / 2) / frame.fitted.width
        let dy = (point.y - frame.view.height / 2) / frame.fitted.height
        let old = clamped(center, in: frame)
        let under = CGPoint(x: old.x + dx / scale, y: old.y + dy / scale)
        multiply(by: factor)
        center = clamped(CGPoint(x: under.x - dx / scale, y: under.y - dy / scale), in: frame)
    }

    /// Moves the photo by a distance on screen, at most to its edge.
    public mutating func move(by distance: CGSize, in frame: Frame) {
        guard isZoomed, frame.fitted.width > 0, frame.fitted.height > 0 else { return }
        let old = clamped(center, in: frame)
        center = clamped(CGPoint(x: old.x - distance.width / (frame.fitted.width * scale),
                                 y: old.y - distance.height / (frame.fitted.height * scale)), in: frame)
    }

    private func clamped(_ point: CGPoint, in frame: Frame) -> CGPoint {
        func clamp(_ value: Double, _ view: Double, _ fitted: Double) -> Double {
            let half = fitted > 0 ? view / (fitted * scale) / 2 : 1
            return half >= 0.5 ? 0.5 : min(max(value, half), 1 - half)
        }
        return CGPoint(x: clamp(point.x, frame.view.width, frame.fitted.width),
                       y: clamp(point.y, frame.view.height, frame.fitted.height))
    }
}
