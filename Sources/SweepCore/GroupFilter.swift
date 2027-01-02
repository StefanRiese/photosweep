import Foundation

/// Which groups are listed, and in which order. Hidden groups keep their marks.
public struct GroupFilter: Codable, Equatable, Sendable {
    public enum Status: String, Codable, CaseIterable, Sendable {
        case toReview
        /// Confirmed or skipped, but not cleaned yet.
        case decided
        case cleaned
    }

    public enum Order: String, Codable, CaseIterable, Sendable {
        case newest, oldest, mostPhotos
    }

    public enum Category: String, Codable, CaseIterable, Sendable {
        case sequences, clutter
    }

    public enum Certainty: String, Codable, CaseIterable, Sendable {
        case all, clear, close
    }

    public static let smallestGroup = 2

    public var category: Category = .sequences
    /// Only for sequences.
    public var certainty: Certainty = .all
    /// Only for clutter.
    public var topic: Topic?

    public var status: Status = .toReview
    /// Only sequences with at least this many photos.
    public var minPhotos = GroupFilter.smallestGroup
    public var year: Int?
    public var order: Order = .newest

    public init() {}

    /// A filter that was saved by an older version does not have every value.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        category = try values.decodeIfPresent(Category.self, forKey: .category) ?? .sequences
        certainty = try values.decodeIfPresent(Certainty.self, forKey: .certainty) ?? .all
        topic = try values.decodeIfPresent(Topic.self, forKey: .topic)
        status = (try? values.decodeIfPresent(Status.self, forKey: .status)) ?? .toReview
        minPhotos = try values.decodeIfPresent(Int.self, forKey: .minPhotos) ?? Self.smallestGroup
        year = try values.decodeIfPresent(Int.self, forKey: .year)
        order = try values.decodeIfPresent(Order.self, forKey: .order) ?? .newest
    }

    /// True if groups are hidden by more than their status.
    public var isNarrowed: Bool {
        switch category {
        case .sequences: year != nil || minPhotos > Self.smallestGroup || certainty != .all
        case .clutter: year != nil || topic != nil
        }
    }

    /// Shows everything again, but stays where the user is.
    public mutating func reset() {
        var fresh = GroupFilter()
        fresh.category = category
        fresh.status = status
        self = fresh
    }

    public func apply(to review: Review, calendar: Calendar = .current) -> [PhotoGroup] {
        let groups = review.groups.filter { group in
            belongs(group, review)
                && (year == nil || Self.year(of: group, calendar) == year)
                && matches(review.state(group.id))
        }
        switch order {
        case .oldest: return groups
        case .newest: return groups.reversed()
        case .mostPhotos:
            return groups.sorted {
                ($0.photos.count, $0.photos[0].date) > ($1.photos.count, $1.photos[0].date)
            }
        }
    }

    private func belongs(_ group: PhotoGroup, _ review: Review) -> Bool {
        switch category {
        case .sequences:
            group.topic == nil && group.photos.count >= minPhotos
                && (certainty == .all || review.isClear(group.id) == (certainty == .clear))
        case .clutter:
            group.topic != nil && (topic == nil || group.topic == topic)
        }
    }

    /// Years that have groups, latest first.
    public static func years(in review: Review, calendar: Calendar = .current) -> [Int] {
        Set(review.groups.map { year(of: $0, calendar) }).sorted(by: >)
    }

    private static func year(of group: PhotoGroup, _ calendar: Calendar) -> Int {
        calendar.component(.year, from: group.photos[0].date)
    }

    private func matches(_ state: GroupState) -> Bool {
        switch status {
        case .toReview: state == .open
        case .decided: state == .confirmed || state == .skipped
        case .cleaned: state == .cleaned
        }
    }
}
