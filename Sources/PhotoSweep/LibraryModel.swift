import Foundation
import Observation
import SweepCore

@MainActor @Observable
final class LibraryModel {
    enum Phase: Equatable {
        case welcome, denied, loading, ready
        case analyzing(done: Int, total: Int)
    }

    let source: PhotoSource
    private(set) var phase = Phase.welcome
    private(set) var photoCount = 0
    /// Photos that could not be analyzed, for example because no preview is on this Mac.
    private(set) var unreadable = 0
    private(set) var review = Review()

    /// The group on screen, and the photos selected in its strip.
    private(set) var groupID: String?
    private(set) var selection: Set<String> = []
    /// The photo that the arrow keys move from.
    private(set) var focused: String?
    private var anchor: String?
    /// Asks before confirming a group of which nothing is kept.
    var asksToDeleteAll = false

    var settings = GroupingSettings()

    private var photos: [Photo] = []
    private var analyses: [String: Analysis] = [:]
    private var scan: Task<Void, Never>?

    init(source: PhotoSource) { self.source = source }

    var group: PhotoGroup? { review.groups.first { $0.id == groupID } }
    var groupNumber: Int? { review.groups.firstIndex { $0.id == groupID }.map { $0 + 1 } }

    // MARK: Scanning

    func startScan() {
        scan?.cancel()
        scan = Task {
            phase = .loading
            guard await source.requestAccess() else { phase = .denied; return }
            photos = await source.photos()
            photoCount = photos.count
            await analyzeAndGroup()
        }
    }

    /// Shows what is analyzed so far.
    func stopScan() {
        scan?.cancel()
    }

    /// Applies changed settings. A longer pause can make more photos worth analyzing.
    func settingsChanged() {
        scan?.cancel()
        scan = Task { await analyzeAndGroup() }
    }

    private func analyzeAndGroup() async {
        let candidates = Grouper.candidates(photos, maxGap: settings.maxGap)
        let missing = candidates.map(\.id).filter { analyses[$0] == nil }
        if !missing.isEmpty { await analyze(missing) }
        let current = scan
        if Task.isCancelled, current?.isCancelled == false { return } // a newer run took over
        unreadable = candidates.filter { analyses[$0.id] == nil }.count
        regroup()
        phase = .ready
    }

    private func analyze(_ ids: [String]) async {
        let source = source
        var done = 0
        phase = .analyzing(done: 0, total: ids.count)
        await withTaskGroup(of: (String, Analysis?).self) { tasks in
            var waiting = ids.makeIterator()
            func addNext() {
                guard !Task.isCancelled, let id = waiting.next() else { return }
                tasks.addTask(priority: .userInitiated) {
                    guard let image = await source.image(id, maxPixels: Analyzer.imageSize, download: false)
                    else { return (id, nil) }
                    return (id, Analyzer.analyze(image))
                }
            }
            for _ in 0..<4 { addNext() }
            for await (id, analysis) in tasks {
                analyses[id] = analysis
                done += 1
                if !Task.isCancelled, done % 10 == 0 || done == ids.count {
                    phase = .analyzing(done: done, total: ids.count)
                }
                addNext()
            }
        }
    }

    private func regroup() {
        let groups = Grouper.groups(photos, analyses: analyses, settings: settings)
        review.update(groups: groups, scores: analyses.compactMapValues(\.score))
        if group == nil { show(review.nextOpen(after: nil) ?? review.groups.first?.id) } else { fixSelection() }
    }

    // MARK: Moving around

    func show(_ id: String?) {
        groupID = id
        select(group?.photos.first { review.isBest($0.id) }?.id)
    }

    func moveGroup(by offset: Int) {
        guard let number = groupNumber else { return }
        let index = number - 1 + offset
        if review.groups.indices.contains(index) { show(review.groups[index].id) }
    }

    func select(_ id: String?) {
        selection = id.map { [$0] } ?? []
        focused = id
        anchor = id
    }

    func addToSelection(_ id: String) {
        if selection.contains(id), selection.count > 1 {
            selection.remove(id)
            if focused == id { focused = group?.photos.first { selection.contains($0.id) }?.id }
        } else {
            selection.insert(id)
            focused = id
        }
        anchor = focused
    }

    func extendSelection(to id: String) {
        guard let ids = group?.photos.map(\.id), let to = ids.firstIndex(of: id) else { return }
        let from = anchor.flatMap(ids.firstIndex(of:)) ?? to
        selection = Set(ids[min(from, to)...max(from, to)])
        focused = id
    }

    func moveFocus(by offset: Int, extend: Bool) {
        guard let ids = group?.photos.map(\.id), let focused, let index = ids.firstIndex(of: focused),
              ids.indices.contains(index + offset) else { return }
        if extend { extendSelection(to: ids[index + offset]) } else { select(ids[index + offset]) }
    }

    private func fixSelection() {
        let ids = Set(group?.photos.map(\.id) ?? [])
        selection.formIntersection(ids)
        if focused.map(ids.contains) != true || selection.isEmpty { show(groupID) }
    }

    // MARK: Choosing

    func toggle(_ id: String) { review.toggle(id) }
    func markSelection(_ mark: Mark) { review.setMark(mark, for: selection) }

    func toggleSelection() {
        guard let focused else { return }
        markSelection(review.mark(focused) == .keep ? .delete : .keep)
    }

    func markAll(_ mark: Mark) {
        if let group { review.setMark(mark, for: group.photos.map(\.id)) }
    }

    func confirm(evenIfNothingIsKept: Bool = false) {
        guard let group else { return }
        if !evenIfNothingIsKept, review.count(.keep, in: group) == 0 {
            asksToDeleteAll = true
            return
        }
        review.setState(.confirmed, for: group.id)
        goToNextOpen()
    }

    func skip() {
        guard let groupID else { return }
        review.setState(.skipped, for: groupID)
        goToNextOpen()
    }

    private func goToNextOpen() {
        if let next = review.nextOpen(after: groupID) { show(next) }
    }

    func splitAtFocus() {
        guard let focused else { return }
        let next = (groupNumber ?? 1) - 1
        review.split(at: focused)
        if group == nil {
            show(review.groups.isEmpty ? nil : review.groups[min(next, review.groups.count - 1)].id)
        } else {
            show(groupID)
        }
    }

    func mergeWithNext() {
        guard let groupID else { return }
        review.mergeWithNext(groupID)
        fixSelection()
    }
}
