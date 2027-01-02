import CoreGraphics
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
    private(set) var review: Review {
        didSet {
            updateVisible()
            loadSizes()
            if review.choices != oldValue.choices { saveChoicesSoon() }
        }
    }
    /// The groups that pass the filter, in the order of the sidebar.
    private(set) var visible: [PhotoGroup] = []
    var filter: GroupFilter {
        didSet {
            guard filter != oldValue else { return }
            saveSetting(filter, "filter")
            updateVisible()
            if !visible.contains(where: { $0.id == groupID }) { show(visible.first?.id) }
        }
    }

    /// The group on screen, and the photos selected in its strip.
    private(set) var groupID: String?
    private(set) var selection: Set<String> = []
    /// The photo that the arrow keys move from.
    private(set) var focused: String?
    private var anchor: String?
    /// Stays the same within a stack, to compare the same detail in every shot.
    var zoom = Zoom()
    /// Asks before confirming a group of which nothing is kept.
    var asksToDeleteAll = false

    var settings: GroupingSettings
    var keys: KeyMap { didSet { saveSetting(keys, "keys") } }

    var showsCleanup = false
    var showsClearCases = false
    private(set) var isDeleting = false
    private var sizes: [String: Int64] = [:]
    private var askedSizes: Set<String> = []
    private(set) var cleanupError: String?

    private var photos: [Photo] = []
    private var analyses: [String: Analysis] = [:]
    private var scan: Task<Void, Never>?
    /// Nil if nothing should be kept, as in the demo.
    private let store: Store?
    private let defaults: UserDefaults?
    private var pendingSave: Task<Void, Never>?

    init(source: PhotoSource, store: Store? = nil, defaults: UserDefaults? = nil) {
        self.source = source
        self.store = store
        self.defaults = defaults
        review = Review(choices: store?.loadChoices() ?? .init())
        filter = Self.setting("filter", defaults) ?? GroupFilter()
        settings = Self.setting("grouping", defaults) ?? GroupingSettings()
        keys = Self.setting("keys", defaults) ?? KeyMap()
    }

    /// True if an earlier scan can be shown again.
    var hasSavedScan: Bool { store?.hasAnalyses ?? false }

    var group: PhotoGroup? { review.groups.first { $0.id == groupID } }
    /// Position in the sidebar. Nil if the filter hides the group.
    var groupNumber: Int? { visible.firstIndex { $0.id == groupID }.map { $0 + 1 } }

    // MARK: Scanning

    func startScan() {
        scan?.cancel()
        scan = Task {
            phase = .loading
            guard await source.requestAccess() else { phase = .denied; return }
            photos = await source.photos()
            photoCount = photos.count
            if let store {
                let photos = photos
                let saved = await Task.detached { store.loadAnalyses(for: photos) }.value
                analyses = saved.merging(analyses.filter { id, _ in saved[id] == nil }) { old, _ in old }
            }
            await analyzeAndGroup()
        }
    }

    /// Shows what is analyzed so far.
    func stopScan() {
        scan?.cancel()
    }

    /// Forgets the saved analysis and starts over. Choices stay.
    func analyzeAgain() {
        analyses = [:]
        try? store?.save([:], for: [])
        startScan()
    }

    /// Applies changed settings. A longer pause can make more photos worth analyzing.
    func settingsChanged() {
        saveSetting(settings, "grouping")
        scan?.cancel()
        scan = Task { await analyzeAndGroup() }
    }

    private func analyzeAndGroup() async {
        let candidates = Grouper.candidates(photos, maxGap: settings.maxGap)
        // Without a fingerprint only the topic was looked for so far.
        func isMissing(_ photo: Photo) -> Bool { analyses[photo.id]?.fingerprint.isEmpty ?? true }
        let missing = candidates.filter(isMissing).map(\.id)
        if !missing.isEmpty {
            await analyze(missing, imageSize: Analyzer.imageSize, with: { Analyzer.analyze($0) })
            await saveAnalyses()
        }
        if settings.findsDocuments, !Task.isCancelled {
            let others = photos.filter { !$0.isScreenshot && analyses[$0.id] == nil }.map(\.id)
            if !others.isEmpty {
                await analyze(others, imageSize: Analyzer.topicImageSize, with: { Analyzer.analyzeTopic($0) })
                await saveAnalyses()
            }
        }
        let current = scan
        if Task.isCancelled, current?.isCancelled == false { return } // a newer run took over
        unreadable = candidates.filter(isMissing).count
        regroup()
        phase = .ready
    }

    private func analyze(
        _ ids: [String], imageSize: Int, with analyzer: @escaping @Sendable (CGImage) -> Analysis?
    ) async {
        let source = source
        var done = 0
        phase = .analyzing(done: 0, total: ids.count)
        await withTaskGroup(of: (String, Analysis?).self) { tasks in
            var waiting = ids.makeIterator()
            func addNext() {
                guard !Task.isCancelled, let id = waiting.next() else { return }
                tasks.addTask(priority: .userInitiated) {
                    guard let image = await source.image(id, maxPixels: imageSize, download: false)
                    else { return (id, nil) }
                    return (id, await Analyzer.inBackground { analyzer(image) })
                }
            }
            for _ in 0..<4 { addNext() }
            for await (id, analysis) in tasks {
                if let analysis { analyses[id] = analysis }
                done += 1
                if !Task.isCancelled, done % 10 == 0 || done == ids.count {
                    phase = .analyzing(done: done, total: ids.count)
                }
                // So that not everything is lost if the app quits during a long first scan.
                if done % 2000 == 0 { await saveAnalyses() }
                addNext()
            }
        }
    }

    // MARK: Saving

    private func saveAnalyses() async {
        guard let store else { return }
        let analyses = analyses, photos = photos
        await Task.detached {
            do { try store.save(analyses, for: photos) } catch { NSLog("Could not save the analysis: \(error)") }
        }.value
    }

    private func saveChoicesSoon() {
        guard store != nil else { return }
        pendingSave?.cancel()
        pendingSave = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { saveChoices() }
        }
    }

    func saveChoices() {
        pendingSave?.cancel()
        do { try store?.save(review.choices) } catch { NSLog("Could not save the choices: \(error)") }
    }

    private func saveSetting(_ value: some Encodable, _ key: String) {
        defaults?.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private static func setting<T: Decodable>(_ key: String, _ defaults: UserDefaults?) -> T? {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    // MARK: Keys

    func perform(_ action: KeyAction, isRepeat: Bool = false) {
        switch action {
        case .previousPhoto: moveFocus(by: -1, extend: false)
        case .nextPhoto: moveFocus(by: 1, extend: false)
        case .selectPrevious: moveFocus(by: -1, extend: true)
        case .selectNext: moveFocus(by: 1, extend: true)
        case .toggle: toggleSelection()
        case .keep: markSelection(.keep)
        case .delete: markSelection(.delete)
        case .previousStack: moveGroup(by: -1)
        case .nextStack: moveGroup(by: 1)
        // Holding the key down must not run through several stacks.
        case .keepAll: if !isRepeat { confirmAll(as: .keep) }
        case .deleteAll: if !isRepeat { confirmAll(as: .delete) }
        case .skip: skip()
        case .confirm: confirm()
        case .zoomIn: zoom.multiply(by: 1.5)
        case .zoomOut: zoom.multiply(by: 1 / 1.5)
        case .wholePhoto: zoom = Zoom()
        }
    }

    // MARK: Groups

    private func regroup() {
        let sequences = Grouper.groups(photos, analyses: analyses, settings: settings)
        let clutter = Grouper.clutter(photos, analyses: analyses, sequences: sequences)
        review.update(groups: sequences + clutter, analyses: analyses, varietyDistance: settings.varietyDistance)
        if group == nil { show(visible.first?.id) } else { fixSelection() }
    }

    private func updateVisible() { visible = filter.apply(to: review) }

    // MARK: Moving around

    func show(_ id: String?) {
        if id != groupID { zoom = Zoom() }
        groupID = id
        loadSizes()
        select((group?.photos.first { review.isBest($0.id) } ?? group?.photos.first)?.id)
    }

    func moveGroup(by offset: Int) {
        guard let number = groupNumber else { show(visible.first?.id); return }
        let index = number - 1 + offset
        if visible.indices.contains(index) { show(visible[index].id) }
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

    /// Keeps or deletes the whole stack. That settles it, so it is confirmed without asking again.
    func confirmAll(as mark: Mark) {
        if let group { finish(group.id, as: .confirmed, marking: mark) }
    }

    func confirm(evenIfNothingIsKept: Bool = false) {
        guard let group else { return }
        if !evenIfNothingIsKept, review.count(.keep, in: group) == 0 {
            asksToDeleteAll = true
            return
        }
        finish(group.id, as: .confirmed)
    }

    /// Open stacks in the sidebar whose suggestion hardly needs a second look.
    var clearCases: [PhotoGroup] {
        visible.filter {
            review.isClear($0.id) && review.state($0.id) == .open && review.count(.keep, in: $0) > 0
        }
    }

    func confirmAll(_ ids: [String]) {
        var changed = review
        for id in ids { changed.setState(.confirmed, for: id) }
        review = changed
        showsClearCases = false
        if !visible.contains(where: { $0.id == groupID }) { show(visible.first?.id) }
    }

    func skip() {
        if let groupID { finish(groupID, as: .skipped) }
    }

    /// Moves on to the next open group in the sidebar, starting over at the top.
    private func finish(_ id: String, as state: GroupState, marking mark: Mark? = nil) {
        let order = visible.map(\.id)
        let start = order.firstIndex(of: id).map { $0 + 1 } ?? 0
        var changed = review
        if let mark, let group = changed.groups.first(where: { $0.id == id }) {
            changed.setMark(mark, for: group.photos.map(\.id))
        }
        changed.setState(state, for: id)
        review = changed
        let next = (order[start...] + order[..<start]).first { review.state($0) == .open && $0 != id }
        if let next { show(next) } else if !visible.contains(where: { $0.id == id }) { show(nil) }
    }

    // MARK: Cleaning up

    /// Everything marked to delete in confirmed stacks, also in stacks that the filter hides.
    var photosToDelete: [Photo] {
        let ids = Set(review.confirmedDeletions)
        return review.groups.flatMap(\.photos).filter { ids.contains($0.id) }
    }

    /// For example "34 MB". Nil if no size is known yet.
    func size(of photos: [Photo]) -> String? {
        let known = photos.compactMap { sizes[$0.id] }
        guard !known.isEmpty else { return nil }
        return known.reduce(0, +).formatted(.byteCount(style: .file))
    }

    /// Asks for the sizes that are on screen: the current stack and everything marked to delete.
    private func loadSizes() {
        let ids = Set((group?.photos ?? []).map(\.id) + review.confirmedDeletions).subtracting(askedSizes)
        guard !ids.isEmpty else { return }
        askedSizes.formUnion(ids)
        Task { sizes.merge(await source.fileSizes(Array(ids))) { _, new in new } }
    }

    func openCleanup() {
        cleanupError = nil
        showsCleanup = true
    }

    /// Keeps a photo of the overview after all. Its stack stays confirmed.
    func rescue(_ id: String) {
        guard let group = review.groups.first(where: { $0.photos.contains { $0.id == id } }) else { return }
        var changed = review
        changed.setMark(.keep, for: [id])
        changed.setState(.confirmed, for: group.id)
        review = changed
    }

    /// Deletes exactly the photos that the overview showed.
    func cleanUp(_ shown: [Photo]) async {
        guard !isDeleting, !shown.isEmpty else { return }
        isDeleting = true
        cleanupError = nil
        defer { isDeleting = false }
        let ids = shown.map(\.id)
        do {
            guard try await source.delete(ids) else { return }
        } catch {
            cleanupError = error.localizedDescription
            return
        }
        let gone = Set(ids)
        photos.removeAll { gone.contains($0.id) }
        photoCount = photos.count
        review.remove(gone)
        saveChoices()
        showsCleanup = false
        if visible.contains(where: { $0.id == groupID }) { fixSelection() } else { show(visible.first?.id) }
    }

    // MARK: Correcting stacks

    func splitAtFocus() {
        guard let focused else { return }
        let next = (groupNumber ?? 1) - 1
        review.split(at: focused)
        if group == nil {
            show(visible.isEmpty ? nil : visible[min(next, visible.count - 1)].id)
        } else {
            show(groupID)
        }
    }

    var canMerge: Bool { groupID.map(review.canMerge) ?? false }

    /// The next group in time, whatever the order of the sidebar.
    func mergeWithNext() {
        guard let groupID else { return }
        review.mergeWithNext(groupID)
        fixSelection()
    }
}
