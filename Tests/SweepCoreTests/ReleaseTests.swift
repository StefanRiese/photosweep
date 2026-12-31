import Foundation
import Testing
@testable import SweepCore

@Suite struct ReleaseTests {
    @Test func versionsAreComparedByNumber() throws {
        let sorted = try ["0.9", "v0.10.0", "1", "1.0.1"].map { try #require(Version($0)) }
        #expect(sorted == sorted.sorted())
        #expect(Version("1") == Version("v1.0.0"))
        #expect(Version("0.10")?.description == "0.10.0")
    }

    @Test(arguments: ["", "v", "1..2", "1.0-beta", "1.2.3.4", "-1", "latest", "+1"])
    func otherTextIsNoVersion(_ text: String) {
        #expect(Version(text) == nil)
    }

    @Test func readsTheAnswerOfGitHub() throws {
        let json = Data("""
            {"tag_name": "v0.2.0", "body": "News", "html_url": "https://github.com/a/b/releases/tag/v0.2.0", "id": 1,
             "assets": [{"name": "other.txt", "browser_download_url": "https://example.com/other"},
                        {"name": "PhotoSweep.zip", "browser_download_url": "https://example.com/zip",
                         "digest": "sha256:ABC1"}]}
            """.utf8)
        let release = try #require(Release(json: json, fileName: "PhotoSweep.zip"))
        #expect(release.version == Version("0.2.0"))
        #expect(release.download.absoluteString == "https://example.com/zip")
        #expect(release.sha256 == "abc1")
        #expect(Release(json: json, fileName: "missing.zip") == nil)
        #expect(Release(json: Data("{}".utf8), fileName: "PhotoSweep.zip") == nil)
    }
}
