import Foundation

/// What the app needs to know about one photo, without the image itself.
public struct Photo: Identifiable, Hashable, Sendable {
    public let id: String
    public let date: Date
    public let width: Int
    public let height: Int
    public let isFavorite: Bool
    public let isEdited: Bool
    public let burstID: String?
    /// Last change in the library. A changed photo is analyzed again.
    public let modified: Date?

    public init(
        id: String, date: Date, width: Int = 0, height: Int = 0,
        isFavorite: Bool = false, isEdited: Bool = false, burstID: String? = nil, modified: Date? = nil
    ) {
        self.id = id
        self.date = date
        self.width = width
        self.height = height
        self.isFavorite = isFavorite
        self.isEdited = isEdited
        self.burstID = burstID
        self.modified = modified
    }
}

/// Result of analyzing one image.
public struct Analysis: Sendable {
    /// Describes the content of the image. Similar images have a small distance.
    public let fingerprint: [Float]
    /// Overall quality, higher is better. Nil if it could not be determined.
    public let score: Double?

    public init(fingerprint: [Float], score: Double?) {
        self.fingerprint = fingerprint
        self.score = score
    }

    /// Euclidean distance. Nil if the fingerprints cannot be compared.
    public func distance(to other: Analysis) -> Double? {
        guard !fingerprint.isEmpty, fingerprint.count == other.fingerprint.count else { return nil }
        var sum: Float = 0
        for i in fingerprint.indices {
            let d = fingerprint[i] - other.fingerprint[i]
            sum += d * d
        }
        return Double(sum.squareRoot())
    }
}

public struct PhotoGroup: Identifiable, Hashable, Sendable {
    public var photos: [Photo]
    public var id: String { photos[0].id }

    /// Photos must not be empty.
    public init(photos: [Photo]) {
        precondition(!photos.isEmpty)
        self.photos = photos
    }
}
