import Foundation

/// Which groups are listed, and in which order. Hidden groups keep their marks.
public struct GroupFilter: Codable, Equatable, Sendable {
    public enum Status: String, Codable, CaseIterable, Sendable {
        case toReview, done, all
    }

    public enum Order: String, Codable, CaseIterable, Sendable {
        case newest, oldest, mostPhotos
    }

    public static let smallestGroup = 2

    public var status: Status = .toReview
    /// Only groups with at least this many photos.
    public var minPhotos = GroupFilter.smallestGroup
    public var year: Int?
    public var order: Order = .newest

    public init() {}

    /// True if groups are hidden by more than their status.
    public var isNarrowed: Bool { minPhotos > Self.smallestGroup || year != nil }

    public func apply(to review: Review, calendar: Calendar = .current) -> [PhotoGroup] {
        let groups = review.groups.filter { group in
            group.photos.count >= minPhotos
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
        case .done: state != .open
        case .all: true
        }
    }
}
