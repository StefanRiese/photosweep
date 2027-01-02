import Foundation

/// Keeps the analysis and the choices between two starts of the app.
public struct Store: Sendable {
    private let folder: URL
    /// Fingerprints from another version of the analysis cannot be compared, so they are ignored.
    private let version: String

    public init(folder: URL, version: String) {
        self.folder = folder
        self.version = version
    }

    private var analysisFile: URL { folder.appending(path: "analysis.plist") }
    private var looksFile: URL { folder.appending(path: "looks.plist") }
    private var choicesFile: URL { folder.appending(path: "choices.json") }

    // MARK: Analysis

    private struct AnalysisFile: Codable {
        var version: String
        var entries: [String: Entry]
    }

    private struct Entry: Codable {
        var modified: Date?
        var quality: Quality
        var topic: Topic?
        var fingerprint: Data
    }

    public var hasAnalyses: Bool { FileManager.default.fileExists(atPath: analysisFile.path) }

    /// Saved results for these photos, without those that were changed since.
    public func loadAnalyses(for photos: [Photo]) -> [String: Analysis] {
        guard let data = try? Data(contentsOf: analysisFile),
              let file = try? PropertyListDecoder().decode(AnalysisFile.self, from: data),
              file.version == version
        else { return [:] }
        var result: [String: Analysis] = [:]
        for photo in photos {
            guard let entry = file.entries[photo.id], entry.modified == photo.modified else { continue }
            let floats = entry.fingerprint.withUnsafeBytes { bytes in
                (0..<bytes.count / 4).map { bytes.loadUnaligned(fromByteOffset: $0 * 4, as: Float.self) }
            }
            result[photo.id] = Analysis(fingerprint: floats, quality: entry.quality, topic: entry.topic)
        }
        return result
    }

    /// Replaces the saved results. Photos that are no longer in the library are dropped.
    public func save(_ analyses: [String: Analysis], for photos: [Photo]) throws {
        var entries: [String: Entry] = [:]
        for photo in photos {
            guard let analysis = analyses[photo.id] else { continue }
            entries[photo.id] = Entry(
                modified: photo.modified, quality: analysis.quality, topic: analysis.topic,
                fingerprint: analysis.fingerprint.withUnsafeBytes { Data($0) })
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try write(encoder.encode(AnalysisFile(version: version, entries: entries)), to: analysisFile)
    }

    // MARK: Looks

    private struct LooksFile: Codable {
        var version: Int
        var entries: [String: LookEntry]
    }

    private struct LookEntry: Codable {
        var modified: Date?
        var coarse: Data
    }

    /// Raise it when looks are made in another way.
    private static let looksVersion = 1

    /// Saved coarse looks of these photos, without those that were changed since.
    public func loadLooks(for photos: [Photo]) -> [String: [UInt8]] {
        guard let data = try? Data(contentsOf: looksFile),
              let file = try? PropertyListDecoder().decode(LooksFile.self, from: data),
              file.version == Self.looksVersion
        else { return [:] }
        var result: [String: [UInt8]] = [:]
        for photo in photos {
            if let entry = file.entries[photo.id], entry.modified == photo.modified { result[photo.id] = [UInt8](entry.coarse) }
        }
        return result
    }

    public func saveLooks(_ looks: [String: [UInt8]], for photos: [Photo]) throws {
        var entries: [String: LookEntry] = [:]
        for photo in photos {
            if let coarse = looks[photo.id] { entries[photo.id] = LookEntry(modified: photo.modified, coarse: Data(coarse)) }
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try write(encoder.encode(LooksFile(version: Self.looksVersion, entries: entries)), to: looksFile)
    }

    // MARK: Choices

    public func loadChoices() -> Review.Choices? {
        guard let data = try? Data(contentsOf: choicesFile) else { return nil }
        return try? JSONDecoder().decode(Review.Choices.self, from: data)
    }

    public func save(_ choices: Review.Choices) throws {
        try write(JSONEncoder().encode(choices), to: choicesFile)
    }

    private func write(_ data: Data, to file: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
    }
}
