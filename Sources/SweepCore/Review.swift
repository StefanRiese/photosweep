import Foundation

public enum Mark: String, Sendable {
    case keep, delete
}

public enum GroupState: String, Sendable {
    case open, confirmed, skipped
}

/// The groups and what the user chose. It only records choices, it never changes a photo.
public struct Review: Sendable {
    public private(set) var groups: [PhotoGroup] = []
    private var scores: [String: Double] = [:]
    /// Choices the user made by hand. Everything else follows the suggestion.
    private var chosen: [String: Mark] = [:]
    private var suggested: [String: Mark] = [:]
    private var best: Set<String> = []
    private var states: [String: GroupState] = [:]

    public init() {}

    /// Shows new groups. Marks made by hand stay, and so does the state of groups that did not change.
    public mutating func update(groups newGroups: [PhotoGroup], scores: [String: Double]) {
        let old = Dictionary(uniqueKeysWithValues: groups.map { ($0.id, $0) })
        states = states.filter { id, _ in
            guard let group = old[id] else { return false }
            return newGroups.contains { $0.id == id && $0.photos.map(\.id) == group.photos.map(\.id) }
        }
        groups = newGroups
        self.scores = scores
        suggestAll()
    }

    // MARK: Reading

    public func mark(_ photoID: String) -> Mark { chosen[photoID] ?? suggested[photoID] ?? .keep }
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

    /// The next open group after this one, starting over at the top.
    public func nextOpen(after groupID: String?) -> String? {
        let start = groups.firstIndex { $0.id == groupID }.map { $0 + 1 } ?? 0
        return (groups[start...] + groups[..<start]).first { state($0.id) == .open }?.id
    }

    // MARK: Choosing

    /// Marks photos. A confirmed or skipped group is open again afterwards.
    public mutating func setMark(_ mark: Mark, for photoIDs: some Sequence<String>) {
        let ids = Set(photoIDs)
        for id in ids { chosen[id] = mark }
        for group in groups where group.photos.contains(where: { ids.contains($0.id) }) {
            states[group.id] = nil
        }
    }

    public mutating func toggle(_ photoID: String) {
        setMark(mark(photoID) == .keep ? .delete : .keep, for: [photoID])
    }

    public mutating func setState(_ state: GroupState, for groupID: String) {
        guard groups.contains(where: { $0.id == groupID }) else { return }
        states[groupID] = state == .open ? nil : state
    }

    // MARK: Correcting groups

    /// Starts a new group at this photo. Does nothing for the first photo of a group.
    /// A part with a single photo is no sequence and disappears from the list.
    public mutating func split(at photoID: String) {
        guard let g = groups.firstIndex(where: { $0.photos.contains { $0.id == photoID } }),
              let p = groups[g].photos.firstIndex(where: { $0.id == photoID }), p > 0
        else { return }
        let photos = groups[g].photos
        states[groups[g].id] = nil
        let parts = [Array(photos[..<p]), Array(photos[p...])].filter { $0.count > 1 }
        groups.replaceSubrange(g...g, with: parts.map(PhotoGroup.init))
        suggestAll()
    }

    /// Joins a group with the one after it.
    public mutating func mergeWithNext(_ groupID: String) {
        guard let g = groups.firstIndex(where: { $0.id == groupID }), g + 1 < groups.count else { return }
        states[groups[g].id] = nil
        states[groups[g + 1].id] = nil
        let photos = (groups[g].photos + groups[g + 1].photos).sorted { ($0.date, $0.id) < ($1.date, $1.id) }
        groups.replaceSubrange(g...(g + 1), with: [PhotoGroup(photos: photos)])
        suggestAll()
    }

    // MARK: Suggestions

    private mutating func suggestAll() {
        suggested = [:]
        best = []
        for group in groups {
            let top = Self.bestPhoto(in: group, scores: scores)
            best.insert(top.id)
            for photo in group.photos {
                let keep = photo.id == top.id || photo.isFavorite || photo.isEdited
                suggested[photo.id] = keep ? .keep : .delete
            }
        }
    }

    /// Favorites first, then edited photos, then the score, then the resolution. The earliest wins a tie.
    static func bestPhoto(in group: PhotoGroup, scores: [String: Double]) -> Photo {
        func rank(_ p: Photo) -> [Double] {
            [p.isFavorite ? 1 : 0, p.isEdited ? 1 : 0,
             scores[p.id] ?? -.greatestFiniteMagnitude, Double(p.width * p.height)]
        }
        var top = group.photos[0]
        for photo in group.photos.dropFirst() where rank(top).lexicographicallyPrecedes(rank(photo)) {
            top = photo
        }
        return top
    }
}
