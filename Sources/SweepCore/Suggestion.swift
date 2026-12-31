import Foundation

/// Which shots of a sequence are worth keeping, and how sure that is.
struct Suggestion: Equatable {
    /// The best shot, and others that show something clearly different.
    var keepers: [String]
    /// Every other shot is clearly worse than the keeper it resembles, or looks just the same.
    var isClear: Bool

    static let mostKeepers = 3
    /// From this difference in rating on, one shot is clearly better than another.
    static let clearGap = 0.25
    /// Up to this distance it does not matter which of two shots is kept.
    static let sameDistance = 0.12
    /// A shot that is this much worse than the best one is not kept, however different it is.
    static let worstExtra = 0.6

    /// With `varietyDistance`, shots that differ at least that much from the best one can be keepers too.
    static func make(
        for group: PhotoGroup, analyses: [String: Analysis], varietyDistance: Double?
    ) -> Suggestion {
        let photos = group.photos
        let ratings = Quality.rate(photos.map { analyses[$0.id]?.quality ?? Quality() })
        let ranks = zip(photos, ratings).map { photo, rating in
            [photo.isFavorite ? 1 : 0, photo.isEdited ? 1 : 0, rating, Double(photo.width * photo.height)]
        }
        // The earliest wins a tie.
        let order = photos.indices.sorted {
            ranks[$1].lexicographicallyPrecedes(ranks[$0]) || (ranks[$0] == ranks[$1] && $0 < $1)
        }
        func distance(_ a: Int, _ b: Int) -> Double? {
            guard let first = analyses[photos[a].id], let second = analyses[photos[b].id] else { return nil }
            return first.distance(to: second)
        }

        var keepers = [order[0]]
        // Of two photos one is meant to go, otherwise they would not be a sequence.
        if let varietyDistance, photos.count > 2 {
            for i in order.dropFirst() where keepers.count < mostKeepers {
                guard ratings[i] >= ratings[order[0]] - worstExtra else { continue }
                if keepers.allSatisfy({ (distance(i, $0) ?? 0) > varietyDistance }) { keepers.append(i) }
            }
        }

        let isClear = photos.indices.allSatisfy { i in
            if keepers.contains(i) { return true }
            let nearest = keepers.compactMap { k in distance(i, k).map { (keeper: k, distance: $0) } }
                .min { $0.distance < $1.distance }
            guard let nearest else { return false }
            return nearest.distance <= sameDistance || ratings[nearest.keeper] - ratings[i] >= clearGap
        }
        return Suggestion(keepers: keepers.map { photos[$0].id }, isClear: isClear)
    }
}
