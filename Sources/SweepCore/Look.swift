/// What an image looks like, whatever its resolution. Copies of the same image have almost the same look,
/// also after they were made smaller and compressed again. Different shots of one scene do not.
public struct Look: Sendable {
    /// Images are drawn into a square of this size first, whatever their shape.
    public static let side = 128
    private static let coarseSide = 16, fineSide = 64, blockSide = 8

    /// Brightness of 16 × 16 fields. Small enough to keep for a whole library.
    public let coarse: [UInt8]
    /// Red, green and blue of 64 × 64 fields, to tell shots of one scene apart.
    let fine: [UInt8]

    /// From `side` × `side` pixels with red, green, blue and one unused byte each.
    public init?(pixels: [UInt8]) {
        guard pixels.count == Self.side * Self.side * 4 else { return nil }
        fine = Self.average(pixels, side: Self.fineSide)
        let colors = Self.average(pixels, side: Self.coarseSide)
        var gray: [UInt8] = []
        for i in stride(from: 0, to: colors.count, by: 3) {
            let red = Int(colors[i]) * 30
            let green = Int(colors[i + 1]) * 59
            let blue = Int(colors[i + 2]) * 11
            gray.append(UInt8((red + green + blue) / 100))
        }
        coarse = gray
    }

    /// Red, green and blue of `side` × `side` fields.
    private static func average(_ pixels: [UInt8], side: Int) -> [UInt8] {
        let step = Self.side / side
        var sums = [Int](repeating: 0, count: side * side * 3)
        for y in 0..<Self.side {
            for x in 0..<Self.side {
                let from = (y * Self.side + x) * 4
                let to = (y / step * side + x / step) * 3
                for channel in 0..<3 { sums[to + channel] += Int(pixels[from + channel]) }
            }
        }
        return sums.map { UInt8($0 / (step * step)) }
    }

    /// Mean difference of two coarse looks, 0 to 255. Only good to find candidates.
    public static func coarseDifference(_ a: [UInt8], _ b: [UInt8]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 255 }
        return a.withUnsafeBufferPointer { a in
            b.withUnsafeBufferPointer { b in
                var sum: Int32 = 0
                for i in 0..<a.count { sum &+= abs(Int32(a[i]) &- Int32(b[i])) }
                return Double(sum) / Double(a.count)
            }
        }
    }

    /// Difference of the part that differs most, 0 to 255. One person who moved is enough for a high value.
    public func difference(to other: Look) -> Double {
        let blocks = Self.fineSide / Self.blockSide
        var sums = [Int](repeating: 0, count: blocks * blocks)
        for i in fine.indices {
            let field = i / 3
            let block = field / Self.fineSide / Self.blockSide * blocks + field % Self.fineSide / Self.blockSide
            sums[block] += abs(Int(fine[i]) - Int(other.fine[i]))
        }
        return Double(sums.max() ?? 0) / Double(Self.blockSide * Self.blockSide * 3)
    }
}
