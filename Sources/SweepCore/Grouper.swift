import Foundation

public struct GroupingSettings: Codable, Equatable, Sendable {
    /// Longest pause between two photos of a sequence, in seconds.
    public var maxGap: TimeInterval
    /// Largest fingerprint distance that still counts as the same scene.
    public var maxDistance: Double

    /// Suggest to keep several shots if they are clearly different.
    public var suggestsVariety: Bool
    /// Look for receipts and documents in all photos, not only in sequences.
    public var findsDocuments: Bool

    public init(maxGap: TimeInterval = 30, maxDistance: Double = 0.5,
                suggestsVariety: Bool = true, findsDocuments: Bool = false) {
        self.maxGap = maxGap
        self.maxDistance = maxDistance
        self.suggestsVariety = suggestsVariety
        self.findsDocuments = findsDocuments
    }

    /// Settings that were saved by an older version do not have every value.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let standard = GroupingSettings()
        maxGap = try values.decodeIfPresent(TimeInterval.self, forKey: .maxGap) ?? standard.maxGap
        maxDistance = try values.decodeIfPresent(Double.self, forKey: .maxDistance) ?? standard.maxDistance
        suggestsVariety = try values.decodeIfPresent(Bool.self, forKey: .suggestsVariety) ?? standard.suggestsVariety
        findsDocuments = try values.decodeIfPresent(Bool.self, forKey: .findsDocuments) ?? standard.findsDocuments
    }

    /// How different two shots of a sequence must be to keep both.
    public var varietyDistance: Double? { suggestsVariety ? maxDistance * 0.7 : nil }
}

public enum Grouper {
    /// A new photo is compared with this many of the latest photos in a group.
    static let lookback = 3
    /// The first photo of a group may differ this much more, so that a slow pan does not become one endless group.
    static let driftFactor = 1.5

    /// Splits photos into runs without a pause longer than `maxGap`.
    public static func sessions(_ photos: [Photo], maxGap: TimeInterval) -> [[Photo]] {
        let sorted = photos.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
        var result: [[Photo]] = []
        for photo in sorted {
            if let last = result.last?.last, photo.date.timeIntervalSince(last.date) <= maxGap {
                result[result.count - 1].append(photo)
            } else {
                result.append([photo])
            }
        }
        return result
    }

    /// Photos that have a neighbor in time. Only these need to be analyzed.
    public static func candidates(_ photos: [Photo], maxGap: TimeInterval) -> [Photo] {
        sessions(photos.filter { !$0.isScreenshot }, maxGap: maxGap).filter { $0.count > 1 }.flatMap { $0 }
    }

    /// Finds sequences of at least two photos that show the same scene.
    /// Photos without an analysis only join the other photos of their burst.
    public static func groups(
        _ photos: [Photo], analyses: [String: Analysis], settings: GroupingSettings
    ) -> [PhotoGroup] {
        var result: [PhotoGroup] = []
        for session in sessions(photos.filter { !$0.isScreenshot }, maxGap: settings.maxGap) where session.count > 1 {
            // Several groups can be open at once: people alternate between two subjects.
            var open: [[Photo]] = []
            for photo in session {
                var best: (index: Int, distance: Double)?
                for (index, group) in open.enumerated() {
                    guard photo.date.timeIntervalSince(group.last!.date) <= settings.maxGap,
                          let d = distance(photo, to: group, analyses: analyses, settings: settings)
                    else { continue }
                    if best == nil || d < best!.distance { best = (index, d) }
                }
                if let best {
                    open[best.index].append(photo)
                } else {
                    open.append([photo])
                }
            }
            result += open.filter { $0.count > 1 }.map { PhotoGroup(photos: $0) }
        }
        return result.sorted { ($0.photos[0].date, $0.id) < ($1.photos[0].date, $1.id) }
    }

    /// Screenshots, receipts and the like, one group for each topic and month.
    /// Photos of a sequence stay there, so that every photo is in one group only.
    public static func clutter(
        _ photos: [Photo], analyses: [String: Analysis], sequences: [PhotoGroup], calendar: Calendar = .current
    ) -> [PhotoGroup] {
        struct Key: Hashable {
            let topic: Topic
            let month: DateComponents
        }
        let taken = Set(sequences.flatMap(\.photos).map(\.id))
        var found: [Key: [Photo]] = [:]
        for photo in photos where !taken.contains(photo.id) {
            guard let topic = photo.isScreenshot ? .screenshot : analyses[photo.id]?.topic else { continue }
            found[Key(topic: topic, month: calendar.dateComponents([.year, .month], from: photo.date)), default: []]
                .append(photo)
        }
        return found.map { key, photos in
            PhotoGroup(photos: photos.sorted { ($0.date, $0.id) < ($1.date, $1.id) }, topic: key.topic)
        }
        .sorted { ($0.photos[0].date, $0.id) < ($1.photos[0].date, $1.id) }
    }

    /// Distance of a photo to a group, or nil if it does not belong there.
    private static func distance(
        _ photo: Photo, to group: [Photo], analyses: [String: Analysis], settings: GroupingSettings
    ) -> Double? {
        if let burst = photo.burstID, group.contains(where: { $0.burstID == burst }) { return 0 }
        guard let own = analyses[photo.id] else { return nil }
        let nearest = group.suffix(lookback)
            .compactMap { analyses[$0.id]?.distance(to: own) }
            .min()
        guard let nearest, nearest <= settings.maxDistance else { return nil }
        if let first = analyses[group[0].id]?.distance(to: own),
           first > settings.maxDistance * driftFactor { return nil }
        return nearest
    }
}
