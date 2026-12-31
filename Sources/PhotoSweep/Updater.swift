import AppKit
import CryptoKit
import Observation
import Security
import SweepCore

/// Looks for a newer release on GitHub and installs it.
@MainActor @Observable
final class Updater {
    enum State: Equatable {
        case idle, checking, upToDate, downloading, restarting
        case available(Release)
        case failed(String)
    }

    /// When to look for updates without being asked.
    enum Schedule: String, CaseIterable {
        case launch, daily, never
    }

    /// Only updates with this signature are installed: made with the certificate in Support/signing-cert.pem.
    nonisolated static let requirement =
        #"identifier "io.github.stefanriese.photosweep" and certificate leaf = H"7a86d01a76882719e494ffe13f2c8065c3f2e6f1""#
    nonisolated static let page = URL(string: "https://github.com/StefanRiese/photosweep/releases/latest")!
    private nonisolated static let feed =
        URL(string: "https://api.github.com/repos/StefanRiese/photosweep/releases/latest")!

    private(set) var state = State.idle
    /// Stays set when the window with the news is closed, for the button in the toolbar.
    private(set) var release: Release?
    var showsWindow = false
    var schedule: Schedule {
        didSet { defaults.set(schedule.rawValue, forKey: "updateCheck") }
    }
    /// The window can be opened several times, but the app is only launched once.
    private var isLaunching = true

    let current = Version(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Up to 0.4.0 the check could only be switched off.
        schedule = defaults.string(forKey: "updateCheck").flatMap(Schedule.init)
            ?? (defaults.bool(forKey: "noUpdateCheck") ? .never : .daily)
    }

    // MARK: Checking

    /// Says nothing unless there is an update.
    func checkInBackground() async {
        let isDue = isCheckDue()
        isLaunching = false
        guard isDue, state == .idle else { return }
        await check()
        if case .available = state { return }
        state = .idle
    }

    func isCheckDue(now: Date = Date()) -> Bool {
        switch schedule {
        case .launch: return isLaunching
        case .daily:
            let last = defaults.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast
            return abs(last.timeIntervalSince(now)) > 24 * 3600
        case .never: return false
        }
    }

    func checkNow() async {
        showsWindow = true
        guard state != .checking, state != .downloading, state != .restarting else { return }
        await check()
    }

    private func check() async {
        state = .checking
        do {
            var request = URLRequest(url: Self.feed, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode
            guard status == 200 || status == 404 else { throw UpdateError.server(status ?? 0) }
            defaults.set(Date(), forKey: "lastUpdateCheck")
            // 404 means that nothing was released yet.
            let found = status == 200 ? Release(json: data, fileName: "PhotoSweep.zip") : nil
            if let found, let current, found.version > current {
                release = found
                state = .available(found)
            } else {
                release = nil
                state = .upToDate
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    // MARK: Installing

    /// Replaces this app and starts the new one. `beforeQuit` saves what is not saved yet.
    func install(_ release: Release, beforeQuit: () -> Void) async {
        guard state != .downloading, state != .restarting else { return }
        state = .downloading
        do {
            let app = Bundle.main.bundleURL
            try Self.checkPlace(of: app)
            let (zip, response) = try await URLSession.shared.download(from: release.download)
            defer { try? FileManager.default.removeItem(at: zip) }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else { throw UpdateError.server(status) }
            try await Task.detached {
                try Self.replace(app, with: zip, sha256: release.sha256, version: release.version)
            }.value
            state = .restarting
            beforeQuit()
            try Self.startAfterQuit(app)
            // macOS does not quit an app while a dialog is attached to its window.
            showsWindow = false
            try? await Task.sleep(for: .seconds(1))
            NSApp.terminate(nil)
            // Something else kept it open. Everything is saved, and the new version waits for this one to end.
            try? await Task.sleep(for: .seconds(3))
            exit(0)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    nonisolated static func checkPlace(of app: URL) throws {
        // macOS runs a downloaded app from a hidden read-only place until it is moved.
        guard app.pathExtension == "app", !app.path.contains("/AppTranslocation/"),
              FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
        else { throw UpdateError.place }
    }

    /// Unpacks and checks the new app. The old one is only touched when everything is fine.
    nonisolated static func replace(
        _ app: URL, with zip: URL, sha256: String?, version: Version, requirement: String = requirement
    ) throws {
        if let sha256 {
            let digest = SHA256.hash(data: try Data(contentsOf: zip, options: .mappedIfSafe))
            guard digest.map({ String(format: "%02x", $0) }).joined() == sha256 else { throw UpdateError.damaged }
        }
        let files = FileManager.default
        // On the same disk as the app, so that replacing it is a single step.
        let folder = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? files.removeItem(at: folder) }
        try run("/usr/bin/ditto", ["-x", "-k", zip.path, folder.path])
        let new = folder.appending(path: "Photo Sweep.app")
        try checkSignature(of: new, requirement: requirement)
        let info = NSDictionary(contentsOf: new.appending(path: "Contents/Info.plist"))
        guard Version(info?["CFBundleShortVersionString"] as? String ?? "") == version else { throw UpdateError.damaged }
        _ = try files.replaceItemAt(app, withItemAt: new)
    }

    nonisolated static func checkSignature(of app: URL, requirement text: String) throws {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess, let requirement,
              SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
        else { throw UpdateError.signature }
    }

    private nonisolated static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw UpdateError.damaged }
    }

    private nonisolated static func startAfterQuit(_ app: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; exec /usr/bin/open \"$2\"",
                             "sh", String(ProcessInfo.processInfo.processIdentifier), app.path]
        try process.run()
    }
}

enum UpdateError: LocalizedError, Equatable {
    case server(Int), place, damaged, signature

    var errorDescription: String? {
        switch self {
        case .server(let status): String(localized: "GitHub did not answer as expected (\(status)). Try again later.")
        case .place: String(localized: "Move Photo Sweep to the Applications folder, open it there and try again.")
        case .damaged: String(localized: "The download is damaged. Nothing was changed.")
        case .signature: String(localized: "The download is not signed by Photo Sweep. Nothing was changed.")
        }
    }
}
