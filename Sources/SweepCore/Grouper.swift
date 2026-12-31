import Foundation

public struct GroupingSettings: Codable, Equatable, Sendable {
    /// Longest pause between two photos of a sequence, in seconds.
    public var maxGap: TimeInterval
    /// Largest fingerprint distance that still counts as the same scene.
    public var maxDistance: Double

    public init(maxGap: TimeInterval = 30, maxDistance: Double = 0.5) {
        self.maxGap = maxGap
        self.maxDistance = maxDistance
    }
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
        sessions(photos, maxGap: maxGap).filter { $0.count > 1 }.flatMap { $0 }
    }

    /// Finds sequences of at least two photos that show the same scene.
    /// Photos without an analysis only join the other photos of their burst.
    public static func groups(
        _ photos: [Photo], analyses: [String: Analysis], settings: GroupingSettings
    ) -> [PhotoGroup] {
        var result: [PhotoGroup] = []
        for session in sessions(photos, maxGap: settings.maxGap) where session.count > 1 {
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
            result += open.filter { $0.count > 1 }.map(PhotoGroup.init)
        }
        return result.sorted { ($0.photos[0].date, $0.id) < ($1.photos[0].date, $1.id) }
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
