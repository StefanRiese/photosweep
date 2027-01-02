import Foundation

public enum Mark: String, Codable, Sendable {
    case keep, delete
}

public enum GroupState: String, Codable, Sendable {
    case open, confirmed, skipped
    /// Confirmed, and everything marked to delete is gone.
    case cleaned
}

/// The groups and what the user chose. It only records choices, it does not change the library.
public struct Review: Sendable {
    public private(set) var groups: [PhotoGroup] = []
    private var analyses: [String: Analysis] = [:]
    private var varietyDistance: Double?
    /// What is worth keeping between two starts of the app.
    public private(set) var choices: Choices
    private var suggested: [String: Mark] = [:]
    private var best: Set<String> = []
    private var clear: Set<String> = []
    /// States of the current groups. Groups that are not listed are open.
    private var states: [String: GroupState] = [:]

    public struct Choices: Codable, Equatable, Sendable {
        /// Marks the user made by hand or confirmed. Everything else follows the suggestion.
        var marks: [String: Mark] = [:]
        /// Confirmed and skipped groups by ID. They only count for a group with exactly these photos.
        var decisions: [String: Decision] = [:]
        /// Nil if saved by a version that did not tell cleaned groups from confirmed ones.
        var tellsCleaned: Bool? = true

        struct Decision: Codable, Equatable, Sendable {
            var state: GroupState
            var photoIDs: [String]
        }

        public init() {}

        /// A confirmed group without anything to delete is done once the others are deleted.
        mutating func markCleaned() {
            for (id, decision) in decisions where decision.state == .confirmed
                && !decision.photoIDs.contains(where: { marks[$0] == .delete }) {
                decisions[id]?.state = .cleaned
            }
            tellsCleaned = true
        }
    }

    public init(choices: Choices = Choices()) {
        self.choices = choices
        if choices.tellsCleaned == nil { self.choices.markCleaned() }
    }

    /// Shows new groups. Marks made by hand stay, and so do decisions about groups with the same photos.
    public mutating func update(groups newGroups: [PhotoGroup], analyses: [String: Analysis], varietyDistance: Double? = nil) {
        groups = newGroups
        self.analyses = analyses
        self.varietyDistance = varietyDistance
        groupsChanged()
    }

    // MARK: Reading

    public func mark(_ photoID: String) -> Mark { choices.marks[photoID] ?? suggested[photoID] ?? .keep }
    /// One of the shots that the app suggests to keep.
    public func isBest(_ photoID: String) -> Bool { best.contains(photoID) }
    /// True if the suggestion for this sequence hardly needs a second look.
    public func isClear(_ groupID: String) -> Bool { clear.contains(groupID) }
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

    /// Marks photos. A group that was decided or cleaned is open again afterwards.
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
    /// Confirmed groups are cleaned then. What is left of them does not come back for review.
    public mutating func remove(_ photoIDs: Set<String>) {
        var decisions: [String: Choices.Decision] = [:]
        for decision in choices.decisions.values {
            let rest = decision.photoIDs.filter { !photoIDs.contains($0) }
            if !rest.isEmpty { decisions[rest[0]] = .init(state: decision.state, photoIDs: rest) }
        }
        choices.decisions = decisions
        choices.marks = choices.marks.filter { !photoIDs.contains($0.key) }
        choices.markCleaned()
        groups = groups.compactMap { group in
            let rest = group.photos.filter { !photoIDs.contains($0.id) }
            return rest.count >= group.smallest ? PhotoGroup(photos: rest, topic: group.topic) : nil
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
        let photos = groups[g].photos, topic = groups[g].topic, smallest = groups[g].smallest
        reopen(groupsWith: Set(photos.map(\.id)))
        let parts = [Array(photos[..<p]), Array(photos[p...])].filter { $0.count >= smallest }
        groups.replaceSubrange(g...g, with: parts.map { PhotoGroup(photos: $0, topic: topic) })
        groupsChanged()
    }

    public func canMerge(_ groupID: String) -> Bool {
        guard let g = groups.firstIndex(where: { $0.id == groupID }), g + 1 < groups.count else { return false }
        return groups[g].topic == nil && groups[g + 1].topic == nil
    }

    /// Joins a sequence with the one after it.
    public mutating func mergeWithNext(_ groupID: String) {
        guard canMerge(groupID), let g = groups.firstIndex(where: { $0.id == groupID }) else { return }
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
        clear = []
        // Nothing is suggested for screenshots and documents: only the user knows which are still needed.
        for group in groups where group.topic == nil {
            let suggestion = Suggestion.make(for: group, analyses: analyses, varietyDistance: varietyDistance)
            best.formUnion(suggestion.keepers)
            if suggestion.isClear { clear.insert(group.id) }
            for photo in group.photos {
                let keep = suggestion.keepers.contains(photo.id) || photo.isFavorite || photo.isEdited
                suggested[photo.id] = keep ? .keep : .delete
            }
        }
    }
}
