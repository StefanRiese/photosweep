import Foundation

/// A version such as 1.2.3.
public struct Version: Comparable, Sendable, CustomStringConvertible {
    private let parts: [Int]

    /// Accepts "1.2.3" and "v1.2.3". Nil for everything else, also for versions such as "1.0-beta".
    public init?(_ text: String) {
        let numbers = (text.hasPrefix("v") ? String(text.dropFirst()) : text)
            .split(separator: ".", omittingEmptySubsequences: false)
        let parts = numbers.compactMap { $0.allSatisfy(\.isASCII) && $0.first?.isNumber == true ? Int($0) : nil }
        guard parts.count == numbers.count, (1...3).contains(parts.count) else { return nil }
        self.parts = parts + Array(repeating: 0, count: 3 - parts.count)
    }

    public var description: String { parts.map(String.init).joined(separator: ".") }

    public static func < (a: Version, b: Version) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
}

/// A release on GitHub, as its API describes it.
public struct Release: Equatable, Sendable {
    public let version: Version
    public let notes: String
    public let page: URL
    public let download: URL
    /// SHA-256 of the download in hexadecimal, if GitHub gives one.
    public let sha256: String?

    /// Nil if there is no usable version or no file with this name.
    public init?(json: Data, fileName: String) {
        struct Answer: Decodable {
            struct Asset: Decodable {
                let name: String
                let browser_download_url: URL
                let digest: String?
            }
            let tag_name: String
            let body: String?
            let html_url: URL
            let assets: [Asset]
        }
        guard let answer = try? JSONDecoder().decode(Answer.self, from: json),
              let version = Version(answer.tag_name),
              let asset = answer.assets.first(where: { $0.name == fileName })
        else { return nil }
        self.version = version
        notes = answer.body ?? ""
        page = answer.html_url
        download = asset.browser_download_url
        sha256 = asset.digest.flatMap { $0.hasPrefix("sha256:") ? String($0.dropFirst(7)).lowercased() : nil }
    }
}
