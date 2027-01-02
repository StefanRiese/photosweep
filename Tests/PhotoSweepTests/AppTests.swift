import AppKit
import CoreImage
import CoreText
import Foundation
import SweepCore
import Testing
import Vision
@testable import PhotoSweep

@Suite struct AnalyzerTests {
    @Test func distanceMatchesVision() throws {
        let a = try #require(DemoLibrary.draw(scene: 1, shot: 0, width: 448).flatMap(Analyzer.featurePrint))
        let b = try #require(DemoLibrary.draw(scene: 4, shot: 0, width: 448).flatMap(Analyzer.featurePrint))
        var expected: Float = 0
        try a.computeDistance(&expected, to: b)
        let own = try #require(Analysis(fingerprint: Analyzer.values(a))
            .distance(to: Analysis(fingerprint: Analyzer.values(b))))
        print("Vision distance \(expected), own distance \(own), \(a.elementCount) values")
        #expect(abs(own - Double(expected)) < 0.01)
    }
}

@Suite struct TopicTests {
    @Test func visionKnowsTheLabels() throws {
        let known = Set(try VNClassifyImageRequest().supportedIdentifiers())
        for label in TopicFinder.labelNames {
            #expect(known.contains(label), "\(label) is unknown")
        }
    }

    /// A white page with lines of text.
    func page(_ lines: [String], width: Int, height: Int, size: Double) throws -> CGImage {
        let c = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        c.setFillColor(CGColor(gray: 0.97, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("Courier" as CFString, size, nil)
        for (i, line) in lines.enumerated() {
            let text = NSAttributedString(string: line, attributes: [.init(kCTFontAttributeName as String): font])
            c.textPosition = CGPoint(x: size * 2, y: Double(height) - size * 1.4 * Double(i + 2))
            CTLineDraw(CTLineCreateWithAttributedString(text), c)
        }
        return try #require(c.makeImage())
    }

    @Test func paperIsTopicAndLandscapeIsNot() throws {
        let letter = try page((0..<30).map { "Line \($0) of a letter about the garden and the weather" },
                              width: 800, height: 1000, size: 20)
        let receipt = try page(["SUPERMARKET", "Main Street 1", "", "Milk        1.29", "Bread       2.49",
                                "Apples      3.10", "Cheese      4.99", "", "TOTAL      11.87", "CASH       20.00",
                                "CHANGE      8.13", "", "THANK YOU"], width: 420, height: 700, size: 24)
        for (name, image) in [("letter", letter), ("receipt", receipt)] {
            print("\(name): utility \(String(describing: Analyzer.rating(image)?.isUtility)), text \(Analyzer.text(image).prefix(12))")
        }
        #expect(Analyzer.analyzeTopic(letter)?.topic == .document)
        #expect(Analyzer.analyzeTopic(receipt)?.topic == .receipt)
        for scene in 0..<8 {
            let landscape = try #require(DemoLibrary.draw(scene: scene, shot: 0, width: Analyzer.topicImageSize))
            let analysis = try #require(Analyzer.analyzeTopic(landscape))
            #expect(analysis.fingerprint.isEmpty)
            #expect(analysis.topic == nil || analysis.topic == .other)
        }
    }
}

@Suite struct QualityMeasuringTests {
    func blurred(_ image: CGImage) throws -> CGImage {
        let input = CIImage(cgImage: image)
        let output = input.clampedToExtent().applyingGaussianBlur(sigma: 4).cropped(to: input.extent)
        return try #require(CIContext().createCGImage(output, from: input.extent))
    }

    @Test func blurredPictureIsLessSharp() throws {
        let image = try #require(DemoLibrary.draw(scene: 1, shot: 0, width: Analyzer.imageSize))
        let sharp = try #require(Analyzer.sharpness(image).whole)
        let soft = try #require(Analyzer.sharpness(blurred(image)).whole)
        print("Sharpness \(sharp), blurred \(soft)")
        #expect(sharp > 2 * soft)
        #expect(Analyzer.analyze(image)?.quality.faces.isEmpty == true)
        // A small preview is not judged.
        #expect(Analyzer.sharpness(try #require(DemoLibrary.draw(scene: 1, shot: 0, width: 300))).whole == nil)
    }

    @Test func subjectIsFoundInFrontOfABlurredBackground() throws {
        let size = Analyzer.imageSize
        let background = try blurred(try #require(DemoLibrary.draw(scene: 3, shot: 0, width: size)))
        let c = try #require(CGContext(
            data: nil, width: background.width, height: background.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        c.draw(background, in: CGRect(x: 0, y: 0, width: background.width, height: background.height))
        // A striped ball in the middle.
        let ball = CGRect(x: 360, y: 200, width: 320, height: 320)
        c.addEllipse(in: ball)
        c.clip()
        for i in 0..<16 {
            c.setFillColor(i % 2 == 0 ? CGColor(red: 0.9, green: 0.1, blue: 0.1, alpha: 1) : CGColor(gray: 1, alpha: 1))
            c.fill(CGRect(x: 360 + i * 20, y: 200, width: 20, height: 320))
        }
        let result = Analyzer.sharpness(try #require(c.makeImage()))
        print("Subject \(String(describing: result.subject)), whole \(String(describing: result.whole))")
        // Finding subjects needs hardware that a virtual Mac may not have.
        if let subject = result.subject { #expect(subject > (try #require(result.whole))) }
    }
}

@MainActor @Suite struct ModelTests {
    static var analyses: [String: Analysis]?

    func scanned(_ source: PhotoSource = DemoLibrary(), store: Store? = nil) async throws -> LibraryModel {
        // The demo pictures are analyzed once. Tests that are not about that start from the saved result.
        let store = store ?? Store(
            folder: FileManager.default.temporaryDirectory.appending(path: "photosweep-\(UUID().uuidString)"),
            version: Analyzer.version)
        if !store.hasAnalyses, let saved = Self.analyses {
            try store.save(saved, for: await DemoLibrary().photos())
        }
        let model = LibraryModel(source: source, store: store)
        model.filter.order = .oldest
        model.startScan()
        for _ in 0..<600 where model.phase != .ready { try await Task.sleep(for: .milliseconds(100)) }
        try #require(model.phase == .ready)
        if Self.analyses == nil { Self.analyses = store.loadAnalyses(for: await DemoLibrary().photos()) }
        return model
    }

    @Test func demoScenesBecomeGroups() async throws {
        Self.analyses = nil
        let model = try await scanned()
        #expect(model.unreadable == 0)
        #expect(model.visible.map(\.photos.count) == [6, 3, 9, 2, 5, 14, 4, 7])
        #expect(model.groupID == "0-0")
    }

    @Test func reviewingAGroup() async throws {
        let model = try await scanned()
        model.select("0-0")
        model.extendSelection(to: "0-5")
        model.markSelection(.delete)
        model.select("0-0")
        model.moveFocus(by: 1, extend: false)
        model.moveFocus(by: 1, extend: true)
        #expect(model.selection == ["0-1", "0-2"])
        model.confirm()
        #expect(model.asksToDeleteAll)
        #expect(model.review.confirmedDeletions.isEmpty)
        model.markSelection(.keep)
        model.confirm()
        #expect(model.review.confirmedDeletions == ["0-0", "0-3", "0-4", "0-5"])
        #expect(model.groupID == "1-0")
        model.skip()
        #expect(model.groupID == "2-0")
    }

    @Test func showsTheSizeOfMarkedPhotos() async throws {
        let model = try await scanned()
        model.confirmAll(as: .delete)
        for _ in 0..<50 where model.size(of: model.photosToDelete) == nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.size(of: model.photosToDelete) == Int64(21_000_000).formatted(.byteCount(style: .file)))
        #expect(model.size(of: []) == nil)
    }

    @Test func clearStacksAreConfirmedTogether() async throws {
        let model = try await scanned()
        let clear = model.clearCases.map(\.id)
        print("Clear: \(clear) of \(model.visible.count)")
        try #require(!clear.isEmpty)
        model.confirmAll(clear)
        #expect(clear.allSatisfy { model.review.state($0) == .confirmed })
        #expect(model.clearCases.isEmpty)
        #expect(!model.visible.contains { clear.contains($0.id) })
        #expect(model.groupID == model.visible.first?.id)
    }

    @Test func keysDoWhatTheirActionSays() async throws {
        let model = try await scanned()
        let first = try #require(model.group)
        model.perform(.nextPhoto)
        #expect(model.focused == first.photos[1].id)
        model.perform(.selectNext)
        #expect(model.selection.count == 2)
        model.perform(.delete)
        #expect(model.selection.allSatisfy { model.review.mark($0) == .delete })
        model.perform(.toggle)
        #expect(model.selection.allSatisfy { model.review.mark($0) == .keep })
        model.perform(.zoomIn)
        #expect(model.zoom.isZoomed)
        model.perform(.wholePhoto)
        #expect(!model.zoom.isZoomed)
        model.perform(.keepAll, isRepeat: true)
        #expect(model.groupID == first.id)
        model.perform(.keepAll)
        #expect(model.review.state(first.id) == .confirmed)
        #expect(model.groupID != first.id)
    }

    @Test func ownKeysAreSaved() throws {
        let name = "PhotoSweepTests-keys"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        LibraryModel(source: DemoLibrary(), defaults: defaults).keys.set(.delete, to: Shortcut(.backspace))
        let next = LibraryModel(source: DemoLibrary(), defaults: defaults)
        #expect(next.keys.action(for: Shortcut(.backspace)) == .delete)
    }

    @Test func readsKeysFromTheKeyboard() throws {
        func shortcut(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) throws -> Shortcut? {
            Shortcut(try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)))
        }
        let keys = KeyMap()
        #expect(try shortcut("X", 7, .shift).flatMap(keys.action) == .deleteAll)
        #expect(try shortcut("x", 7).flatMap(keys.action) == .delete)
        #expect(try shortcut("\u{F702}", 123, [.function, .numericPad]).flatMap(keys.action) == .previousPhoto)
        #expect(try shortcut("\u{3}", 76, .numericPad).flatMap(keys.action) == .confirm)
        #expect(try shortcut("x", 7, .command) == nil)
        #expect(try shortcut("\u{1b}", 53) == nil)
        #expect(try shortcut("\t", 48) == nil)
        #expect(try shortcut("\u{7f}", 51)?.name == "⌫")
        #expect(try shortcut("\u{F704}", 122, .function)?.name == "F1")
    }

    @Test func keepAllAndDeleteAllConfirmOnlyTheOpenStack() async throws {
        let model = try await scanned()
        let others = model.visible.dropFirst(2)
        let before = others.map { model.review.count(.delete, in: $0) }
        model.confirmAll(as: .delete)
        #expect(!model.asksToDeleteAll)
        #expect(model.review.state("0-0") == .confirmed)
        #expect(model.photosToDelete.map(\.id) == ["0-0", "0-1", "0-2", "0-3", "0-4", "0-5"])
        #expect(model.groupID == "1-0")
        model.confirmAll(as: .keep)
        #expect(model.review.state("1-0") == .confirmed)
        #expect(model.photosToDelete.count == 6)
        #expect(model.groupID == "2-0")
        #expect(others.allSatisfy { model.review.state($0.id) == .open })
        #expect(others.map { model.review.count(.delete, in: $0) } == before)
        // A confirmed stack can still be changed.
        model.show("0-0")
        model.confirmAll(as: .keep)
        #expect(model.review.state("0-0") == .confirmed)
        #expect(model.photosToDelete.isEmpty)
    }

    @Test func screenshotsAreTheirOwnCategory() async throws {
        let model = try await scanned()
        model.filter.category = .clutter
        #expect(model.visible.flatMap(\.photos).map(\.id) == ["s-0", "s-1", "s-2", "s-3", "s-4"])
        #expect(model.visible.allSatisfy { $0.topic == .screenshot })
        #expect(model.focused == "s-0")
        #expect(model.review.count(.delete, in: model.visible[0]) == 0)
    }

    @Test func zoomStaysWithinAStack() async throws {
        let model = try await scanned()
        model.zoom.multiply(by: 3)
        model.select("0-3")
        #expect(model.zoom.scale == 3)
        model.confirm()
        #expect(!model.zoom.isZoomed)
    }

    @Test func filterMovesToAVisibleGroup() async throws {
        let model = try await scanned()
        model.show("1-0")
        model.filter.minPhotos = 5
        #expect(model.visible.map(\.id) == ["0-0", "2-0", "4-0", "5-0", "7-0"])
        #expect(model.groupID == "0-0")
        for _ in 0..<5 { model.confirm() }
        #expect(model.visible.isEmpty)
        #expect(model.group == nil)
        model.filter.minPhotos = 2
        #expect(model.visible.map(\.id) == ["1-0", "3-0", "6-0"])
    }

    @Test func secondStartDoesNotAnalyzeAgain() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "photosweep-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Store(folder: folder, version: Analyzer.version)
        let first = try await scanned(store: store)
        first.confirm()
        first.saveChoices()

        // Has the photos, but no images: only saved results can produce groups.
        let second = try await scanned(BlindLibrary(), store: store)
        #expect(second.hasSavedScan)
        #expect(second.unreadable == 0)
        #expect(second.review.groups == first.review.groups)
        #expect(second.review.state("0-0") == .confirmed)
        #expect(second.review.confirmedDeletions == first.review.confirmedDeletions)
    }
}

@MainActor @Suite struct CleanupTests {
    @Test func rescuingAPhotoLeavesTheOthersMarked() async throws {
        let model = try await ModelTests().scanned()
        model.confirmAll(as: .delete)
        model.rescue("0-2")
        #expect(model.review.state("0-0") == .confirmed)
        #expect(model.photosToDelete.map(\.id) == ["0-0", "0-1", "0-3", "0-4", "0-5"])
    }

    /// Records what would be deleted.
    final class Recorder: PhotoSource, @unchecked Sendable {
        var deleted: [String] = []
        var answer: Result<Bool, Error> = .success(true)
        func requestAccess() async -> Bool { true }
        func photos() async -> [Photo] { await DemoLibrary().photos().filter { !deleted.contains($0.id) } }
        func image(_ id: String, maxPixels: Int, download: Bool) async -> CGImage? {
            await DemoLibrary().image(id, maxPixels: maxPixels, download: download)
        }
        func fileSizes(_ ids: [String]) async -> [String: Int64] { [:] }
        func videos() async -> [Photo] { [] }
        func frames(_ id: String, at parts: [Double]) async -> [CGImage] { [] }
        func add(_ file: ImportFile, insteadOf smaller: Photo?) async throws {}
        func delete(_ ids: [String]) async throws -> Bool {
            let ok = try answer.get()
            if ok { deleted += ids }
            return ok
        }
    }

    @Test func onlyConfirmedMarksAreDeletedAlsoAfterARestart() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "photosweep-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = Store(folder: folder, version: Analyzer.version)
        let library = Recorder()
        let before = try await ModelTests().scanned(library, store: store)
        before.confirmAll(as: .keep)
        before.show("0-0")
        before.select("0-3")
        before.markSelection(.delete)
        before.confirm()
        before.select("1-0")
        before.extendSelection(to: "1-2")
        before.markSelection(.delete) // stack 1 is marked, but not confirmed
        before.saveChoices()
        #expect(library.deleted.isEmpty)

        let model = try await ModelTests().scanned(library, store: store)
        #expect(model.photosToDelete.map(\.id) == ["0-3"])
        library.answer = .success(false)
        await model.cleanUp(model.photosToDelete)
        #expect(model.photosToDelete.map(\.id) == ["0-3"])
        library.answer = .failure(CocoaError(.fileWriteUnknown))
        await model.cleanUp(model.photosToDelete)
        #expect(model.cleanupError != nil)
        #expect(library.deleted.isEmpty)
        library.answer = .success(true)
        await model.cleanUp(model.photosToDelete)
        #expect(library.deleted == ["0-3"])
        #expect(model.photosToDelete.isEmpty)
        #expect(model.review.state("0-0") == .cleaned)
        #expect(!model.visible.contains { $0.id == "0-0" })
        model.filter.status = .cleaned
        #expect(model.visible.map(\.id) == ["0-0"])

        let after = try await ModelTests().scanned(library, store: store)
        #expect(after.review.state("0-0") == .cleaned)
        #expect(after.photosToDelete.isEmpty)
        #expect(after.review.mark("1-0") == .delete)
    }
}

@MainActor @Suite struct UpdateScheduleTests {
    /// Settings of their own, so that nothing on this Mac is changed.
    let defaults: UserDefaults = {
        let name = "photosweep-tests-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }()

    @Test func dailyIsTheDefaultAndRespectsTheLastCheck() {
        let updater = Updater(defaults: defaults)
        #expect(updater.schedule == .daily)
        #expect(updater.isCheckDue())
        defaults.set(Date(), forKey: "lastUpdateCheck")
        #expect(!updater.isCheckDue())
        #expect(updater.isCheckDue(now: Date().addingTimeInterval(25 * 3600)))
    }

    @Test func everyLaunchIgnoresTheLastCheck() {
        defaults.set(Date(), forKey: "lastUpdateCheck")
        Updater(defaults: defaults).schedule = .launch
        let next = Updater(defaults: defaults)
        #expect(next.schedule == .launch)
        #expect(next.isCheckDue())
    }

    @Test func neverStaysNever() async {
        defaults.set(true, forKey: "noUpdateCheck") // switched off in an older version
        let updater = Updater(defaults: defaults)
        #expect(updater.schedule == .never)
        #expect(!updater.isCheckDue())
        await updater.checkInBackground()
        #expect(updater.state == .idle)
        // Only the launch itself counts, not opening the window again.
        updater.schedule = .launch
        #expect(!updater.isCheckDue())
    }
}

@Suite struct UpdaterTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "photosweep-\(UUID().uuidString)")
    let identifier = #"identifier "io.github.stefanriese.photosweep""#

    /// A small signed app and a zip of it.
    func makeApp(_ version: String, in name: String) throws -> (app: URL, zip: URL) {
        let app = folder.appending(path: "\(name)/Photo Sweep.app")
        let program = app.appending(path: "Contents/MacOS/PhotoSweep")
        try FileManager.default.createDirectory(
            at: program.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: program)
        let info: NSDictionary = ["CFBundleIdentifier": "io.github.stefanriese.photosweep",
                                  "CFBundleExecutable": "PhotoSweep", "CFBundlePackageType": "APPL",
                                  "CFBundleShortVersionString": version]
        try info.write(to: app.appending(path: "Contents/Info.plist"))
        try run("/usr/bin/codesign", "--force", "--sign", "-", app.path)
        let zip = folder.appending(path: "\(name).zip")
        try run("/usr/bin/ditto", "-c", "-k", "--keepParent", app.path, zip.path)
        return (app, zip)
    }

    func run(_ tool: String, _ arguments: String...) throws {
        let process = try Process.run(URL(fileURLWithPath: tool), arguments: arguments)
        process.waitUntilExit()
        try #require(process.terminationStatus == 0)
    }

    func version(_ app: URL) -> String? {
        NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
    }

    @Test func onlyAGoodUpdateReplacesTheApp() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = try makeApp("0.1.0", in: "old").app
        let zip = try makeApp("0.2.0", in: "new").zip
        let new = try #require(Version("0.2.0"))

        #expect(throws: UpdateError.signature) { // not signed with the release certificate
            try Updater.replace(old, with: zip, sha256: nil, version: new)
        }
        #expect(throws: UpdateError.damaged) {
            try Updater.replace(old, with: zip, sha256: "00", version: new, requirement: identifier)
        }
        #expect(throws: UpdateError.damaged) { // says it is another version
            try Updater.replace(old, with: zip, sha256: nil, version: Version("0.3.0")!, requirement: identifier)
        }
        #expect(version(old) == "0.1.0")

        try Updater.replace(old, with: zip, sha256: nil, version: new, requirement: identifier)
        #expect(version(old) == "0.2.0")
        try Updater.checkSignature(of: old, requirement: identifier)
    }

    @Test func aChangedAppIsRejected() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = try makeApp("0.2.0", in: "new").app
        try Updater.checkSignature(of: app, requirement: identifier)
        try Data("x".utf8).write(to: app.appending(path: "Contents/MacOS/extra"))
        #expect(throws: UpdateError.signature) { try Updater.checkSignature(of: app, requirement: identifier) }
    }

    @MainActor @Test func releaseNotesAreReadable() {
        let notes = UpdateView.formatted("\n### Added\n\n- One `thing`.\n  More.\n")
        #expect(String(notes.characters) == "Added\n\n• One thing.\n  More.\n")
    }

    @Test func hiddenDownloadPlaceIsRefused() {
        #expect(throws: UpdateError.place) {
            try Updater.checkPlace(of: URL(fileURLWithPath: "/private/var/folders/x/AppTranslocation/1/d/Photo Sweep.app"))
        }
    }
}

struct BlindLibrary: PhotoSource {
    func videos() async -> [Photo] { [] }
    func frames(_ id: String, at parts: [Double]) async -> [CGImage] { [] }
    func add(_ file: ImportFile, insteadOf smaller: Photo?) async throws {}
    func requestAccess() async -> Bool { true }
    func photos() async -> [Photo] { await DemoLibrary().photos() }
    func image(_ id: String, maxPixels: Int, download: Bool) async -> CGImage? { nil }
    func fileSizes(_ ids: [String]) async -> [String: Int64] { [:] }
    func delete(_ ids: [String]) async throws -> Bool { false }
}
