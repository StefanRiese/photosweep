import Foundation

/// A photo or video on the disk that may be imported.
public struct ImportFile: Identifiable, Hashable, Sendable {
    public let url: URL
    public let width: Int
    public let height: Int
    /// Seconds. Nil for a photo.
    public let duration: Double?
    /// True if the file itself says when it was taken. Messengers remove that.
    public let hasDate: Bool
    public let hasPlace: Bool
    /// The best guess if the file does not say when it was taken.
    public let guessedDate: Date?
    /// The same for the photo and the video of a Live Photo.
    public let liveID: String?
    /// The video that belongs to this photo.
    public private(set) var liveVideo: URL?

    public var id: String { url.path }
    public var pixels: Int { width * height }
    public var isVideo: Bool { duration != nil }

    public init(
        url: URL, width: Int, height: Int, duration: Double? = nil, hasDate: Bool = false, hasPlace: Bool = false,
        guessedDate: Date? = nil, liveID: String? = nil
    ) {
        self.url = url
        self.width = width
        self.height = height
        self.duration = duration
        self.hasDate = hasDate
        self.hasPlace = hasPlace
        self.guessedDate = guessedDate
        self.liveID = liveID
    }

    /// Puts photos and videos that are one Live Photo together.
    public static func joiningLivePhotos(_ files: [ImportFile]) -> [ImportFile] {
        var videos: [String: URL] = [:]
        for file in files where file.isVideo {
            if let id = file.liveID { videos[id] = file.url }
        }
        let photoIDs = Set(files.filter { !$0.isVideo }.compactMap(\.liveID))
        return files.compactMap { file in
            guard let id = file.liveID else { return file }
            if file.isVideo { return photoIDs.contains(id) ? nil : file }
            var joined = file
            joined.liveVideo = videos[id]
            return joined
        }
    }

    /// The day, and the time if there is one, in names such as `IMG-20240131-WA0007.jpg`
    /// and `WhatsApp Image 2024-01-31 at 17.04.33.jpeg`.
    public static func date(inName name: String, calendar: Calendar = .current) -> Date? {
        let pattern = #/(?:^|[^0-9])((?:19|20)[0-9]{2})([-_.]?)([0-9]{2})\2([0-9]{2})(?:(?:[-_ T]| at | um )([0-9]{1,2})[-_.:]?([0-9]{2})[-_.:]?([0-9]{2})[0-9]{0,3}(?:\s?([AaPp])[Mm])?)?(?![0-9])/#
        guard let found = name.firstMatch(of: pattern)?.output,
              let year = Int(found.1), let month = Int(found.3), let day = Int(found.4) else { return nil }
        var parts = DateComponents(year: year, month: month, day: day, hour: 12)
        if let hour = found.5.flatMap({ Int($0) }), let minute = found.6.flatMap({ Int($0) }),
           let second = found.7.flatMap({ Int($0) }) {
            parts.hour = hour
            if let half = found.8?.lowercased() { parts.hour = hour % 12 + (half == "p" ? 12 : 0) }
            parts.minute = minute
            parts.second = second
        }
        parts.calendar = calendar
        return parts.isValidDate ? calendar.date(from: parts) : nil
    }
}

/// What comparing a file with the library and the other files found.
public enum ImportFinding: Hashable, Sendable {
    case new
    /// The library has this image, but smaller.
    case larger(than: String)
    case inLibrary(String)
    /// Another chosen file shows the same and is at least as large.
    case repeated(String)
}

/// The rules for what counts as a copy.
public enum ImportMatcher {
    /// Largest difference of two looks that are still the same image.
    public static let maxDifference = 6.0
    /// Frames of a video are compressed more, and not always from exactly the same moment.
    public static let maxFrameDifference = 14.0
    static let maxCoarseDifference = 8.0

    /// An image of the library, as far as it is needed to find candidates.
    public struct Known: Sendable {
        public let photo: Photo
        public let coarse: [UInt8]

        public init(photo: Photo, coarse: [UInt8]) {
            self.photo = photo
            self.coarse = coarse
        }
    }

    /// True if a close look is worth it.
    public static func isCandidate(_ a: [UInt8], _ b: [UInt8]) -> Bool { Look.coarseDifference(a, b) <= maxCoarseDifference }

    /// Rounding while resizing changes the shape of an image a little.
    public static func sameShape(_ a: (width: Int, height: Int), _ b: (width: Int, height: Int)) -> Bool {
        guard a.width > 0, a.height > 0, b.width > 0, b.height > 0 else { return false }
        let ratio = Double(a.width) * Double(b.height) / (Double(a.height) * Double(b.width))
        return ratio > 0.97 && ratio < 1 / 0.97
    }

    public static func sameLength(_ a: Double, _ b: Double) -> Bool { abs(a - b) <= max(0.3, min(a, b) * 0.005) }

    /// The photos that look most alike, best first. They still need a close look.
    public static func candidates(
        for coarse: [UInt8], width: Int, height: Int, in library: [Known], limit: Int = 8
    ) -> [Photo] {
        library.compactMap { known -> (photo: Photo, difference: Double)? in
            guard sameShape((width, height), (known.photo.width, known.photo.height)) else { return nil }
            let difference = Look.coarseDifference(coarse, known.coarse)
            return difference <= maxCoarseDifference ? (known.photo, difference) : nil
        }
        .sorted { $0.difference < $1.difference }
        .prefix(limit).map(\.photo)
    }

    /// Decides with all copies that the library has of a file.
    public static func finding(pixels: Int, copies: [(photo: Photo, difference: Double)]) -> ImportFinding {
        let best = copies.sorted { $0.difference < $1.difference }.map(\.photo)
        // A few pixels more are no better image.
        func isLarger(than photo: Photo) -> Bool { Double(pixels) > Double(photo.width * photo.height) * 1.1 }
        if let same = best.first(where: { !isLarger(than: $0) }) { return .inLibrary(same.id) }
        return best.first.map { .larger(than: $0.id) } ?? .new
    }
}
