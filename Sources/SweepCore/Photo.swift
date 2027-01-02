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
    public let isScreenshot: Bool
    /// Last change in the library. A changed photo is analyzed again.
    public let modified: Date?
    /// Seconds. Nil for a photo.
    public let duration: Double?

    public init(
        id: String, date: Date, width: Int = 0, height: Int = 0,
        isFavorite: Bool = false, isEdited: Bool = false, burstID: String? = nil,
        isScreenshot: Bool = false, modified: Date? = nil, duration: Double? = nil
    ) {
        self.id = id
        self.date = date
        self.width = width
        self.height = height
        self.isFavorite = isFavorite
        self.isEdited = isEdited
        self.burstID = burstID
        self.isScreenshot = isScreenshot
        self.modified = modified
        self.duration = duration
    }
}

/// Kinds of pictures that are often only needed for a short time.
public enum Topic: String, Codable, CaseIterable, Sendable {
    case screenshot, receipt, document, whiteboard
    /// Practical, but none of the others: a parking space, a label, a serial number.
    case other
}

/// Result of analyzing one image.
public struct Analysis: Sendable {
    /// Describes the content of the image. Similar images have a small distance.
    /// Empty if only the topic was looked for.
    public let fingerprint: [Float]
    public let quality: Quality
    public let topic: Topic?

    public init(fingerprint: [Float], quality: Quality = Quality(), topic: Topic? = nil) {
        self.fingerprint = fingerprint
        self.quality = quality
        self.topic = topic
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
    /// Nil for a sequence of similar photos.
    public let topic: Topic?
    public var id: String { photos[0].id }
    /// Fewer photos than this are no group.
    var smallest: Int { topic == nil ? 2 : 1 }

    /// Photos must not be empty.
    public init(photos: [Photo], topic: Topic? = nil) {
        precondition(!photos.isEmpty)
        self.photos = photos
        self.topic = topic
    }
}
