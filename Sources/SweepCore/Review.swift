import Foundation

public enum Mark: String, Codable, Sendable {
    case keep, delete
}

public enum GroupState: String, Codable, Sendable {
    case open, confirmed, skipped
}

/// The groups and what the user chose. It only records choices, it does not change the library.
public struct Review: Sendable {
    public private(set) var groups: [PhotoGroup] = []
    private var qualities: [String: Quality] = [:]
    /// What is worth keeping between two starts of the app.
    public private(set) var choices: Choices
    private var suggested: [String: Mark] = [:]
    private var best: Set<String> = []
    /// States of the current groups. Groups that are not listed are open.
    private var states: [String: GroupState] = [:]

    public struct Choices: Codable, Equatable, Sendable {
        /// Marks the user made by hand or confirmed. Everything else follows the suggestion.
        var marks: [String: Mark] = [:]
        /// Confirmed and skipped groups by ID. They only count for a group with exactly these photos.
        var decisions: [String: Decision] = [:]

        struct Decision: Codable, Equatable, Sendable {
            var state: GroupState
            var photoIDs: [String]
        }

        public init() {}
    }

    public init(choices: Choices = Choices()) { self.choices = choices }

    /// Shows new groups. Marks made by hand stay, and so do decisions about groups with the same photos.
    public mutating func update(groups newGroups: [PhotoGroup], qualities: [String: Quality]) {
        groups = newGroups
        self.qualities = qualities
        groupsChanged()
    }

    // MARK: Reading

    public func mark(_ photoID: String) -> Mark { choices.marks[photoID] ?? suggested[photoID] ?? .keep }
    public func isBest(_ photoID: String) -> Bool { best.contains(photoID) }
    public func state(_ groupID: String) -> GroupState { states[groupID] ?? .open }

    public func count(_ mark: Mark, in group: PhotoGroup) -> Int {
        group.photos.filter { self.mark($0.id) == mark }.count
    }

    /// Photos marked for deletion in confirmed groups.
    public var confirmedDeletions: [String] {
        groups.filter { state($0.id) == .confirmed }
            .flatMap(\.photos).map(\.id).filter { mark($0) == .delete }
    }

    public var openCount: Int { groups.filter { state($0.id) == .open }.count }

    // MARK: Choosing

    /// Marks photos. A confirmed or skipped group is open again afterwards.
    public mutating func setMark(_ mark: Mark, for photoIDs: some Sequence<String>) {
        let ids = Set(photoIDs)
        for id in ids { choices.marks[id] = mark }
        reopen(groupsWith: ids)
    }

    public mutating func toggle(_ photoID: String) {
        setMark(mark(photoID) == .keep ? .delete : .keep, for: [photoID])
    }

    public mutating func setState(_ state: GroupState, for groupID: String) {
        guard let group = groups.first(where: { $0.id == groupID }) else { return }
        let ids = group.photos.map(\.id)
        reopen(groupsWith: Set(ids))
        guard state != .open else { return }
        if state == .confirmed {
            // From now on the marks no longer follow a suggestion that may change.
            for id in ids { choices.marks[id] = mark(id) }
        }
        states[groupID] = state
        choices.decisions[groupID] = .init(state: state, photoIDs: ids)
    }

    /// Forgets decisions about these photos, also for groups that other settings would show.
    private mutating func reopen(groupsWith ids: Set<String>) {
        for (id, decision) in choices.decisions where !ids.isDisjoint(with: decision.photoIDs) {
            choices.decisions[id] = nil
            states[id] = nil
        }
    }

    /// Takes photos out that were deleted from the library.
    /// What is left of a confirmed group stays confirmed, so it does not come back for review.
    public mutating func remove(_ photoIDs: Set<String>) {
        var decisions: [String: Choices.Decision] = [:]
        for decision in choices.decisions.values {
            let rest = decision.photoIDs.filter { !photoIDs.contains($0) }
            if rest.count > 1 { decisions[rest[0]] = .init(state: decision.state, photoIDs: rest) }
        }
        choices.decisions = decisions
        choices.marks = choices.marks.filter { !photoIDs.contains($0.key) }
        groups = groups.compactMap { group in
            let rest = group.photos.filter { !photoIDs.contains($0.id) }
            return rest.count > 1 ? PhotoGroup(photos: rest) : nil
        }
        groupsChanged()
    }

    // MARK: Correcting groups

    /// Starts a new group at this photo. Does nothing for the first photo of a group.
    /// A part with a single photo is no sequence and disappears from the list.
    public mutating func split(at photoID: String) {
        guard let g = groups.firstIndex(where: { $0.photos.contains { $0.id == photoID } }),
              let p = groups[g].photos.firstIndex(where: { $0.id == photoID }), p > 0
        else { return }
        let photos = groups[g].photos
        reopen(groupsWith: Set(photos.map(\.id)))
        let parts = [Array(photos[..<p]), Array(photos[p...])].filter { $0.count > 1 }
        groups.replaceSubrange(g...g, with: parts.map(PhotoGroup.init))
        groupsChanged()
    }

    /// Joins a group with the one after it.
    public mutating func mergeWithNext(_ groupID: String) {
        guard let g = groups.firstIndex(where: { $0.id == groupID }), g + 1 < groups.count else { return }
        let photos = (groups[g].photos + groups[g + 1].photos).sorted { ($0.date, $0.id) < ($1.date, $1.id) }
        reopen(groupsWith: Set(photos.map(\.id)))
        groups.replaceSubrange(g...(g + 1), with: [PhotoGroup(photos: photos)])
        groupsChanged()
    }

    // MARK: Suggestions

    private mutating func groupsChanged() {
        states = [:]
        for group in groups {
            if let decision = choices.decisions[group.id], decision.photoIDs == group.photos.map(\.id) {
                states[group.id] = decision.state
            }
        }
        suggested = [:]
        best = []
        for group in groups {
            let top = Self.bestPhoto(in: group, qualities: qualities)
            best.insert(top.id)
            for photo in group.photos {
                let keep = photo.id == top.id || photo.isFavorite || photo.isEdited
                suggested[photo.id] = keep ? .keep : .delete
            }
        }
    }

    /// Favorites first, then edited photos, then the rating, then the resolution. The earliest wins a tie.
    static func bestPhoto(in group: PhotoGroup, qualities: [String: Quality]) -> Photo {
        let ratings = Quality.rate(group.photos.map { qualities[$0.id] ?? Quality() })
        let ranks = zip(group.photos, ratings).map { photo, rating in
            [photo.isFavorite ? 1 : 0, photo.isEdited ? 1 : 0, rating, Double(photo.width * photo.height)]
        }
        var top = 0
        for i in ranks.indices where ranks[top].lexicographicallyPrecedes(ranks[i]) { top = i }
        return group.photos[top]
    }
}
