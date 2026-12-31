#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
import Testing
@testable import SweepCore

@Suite struct ZoomTests {
    /// The photo fits as 400 x 300, with empty space above and below.
    let frame = Zoom.Frame(view: CGSize(width: 400, height: 400), photoWidth: 4000, photoHeight: 3000)

    @Test func startsWithTheWholePhoto() {
        var zoom = Zoom()
        #expect(zoom.offset(in: frame) == .zero)
        zoom.move(by: CGSize(width: 50, height: 50), in: frame)
        #expect(zoom == Zoom())
    }

    @Test func scaleStaysInItsLimits() {
        var zoom = Zoom()
        zoom.multiply(by: 0.1)
        #expect(zoom.scale == 1)
        zoom.multiply(by: 1000)
        #expect(zoom.scale == Zoom.maxScale)
    }

    @Test func pointUnderTheMouseStays() {
        var zoom = Zoom()
        let point = CGPoint(x: 260, y: 230)
        zoom.multiply(by: 4, at: point, in: frame)
        // The point was 60, 30 from the middle, and is now four times as far from the middle of the photo.
        let offset = zoom.offset(in: frame)
        #expect(abs(offset.width + 60 * 4 - 60) < 0.001)
        #expect(abs(offset.height + 30 * 4 - 30) < 0.001)
    }

    @Test func movingStopsAtTheEdge() {
        var zoom = Zoom()
        zoom.multiply(by: 2)
        zoom.move(by: CGSize(width: 9999, height: 9999), in: frame)
        #expect(abs(zoom.offset(in: frame).width - 200) < 0.001)
        #expect(abs(zoom.offset(in: frame).height - 100) < 0.001)
        // No dead travel on the way back.
        zoom.move(by: CGSize(width: -10, height: 0), in: frame)
        #expect(abs(zoom.offset(in: frame).width - 190) < 0.001)
    }

    @Test func zoomingOutCentersAgain() {
        var zoom = Zoom()
        zoom.multiply(by: 4, at: CGPoint(x: 10, y: 100), in: frame)
        zoom.multiply(by: 0.01)
        #expect(zoom == Zoom())
    }
}
