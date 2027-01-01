import Foundation
import Testing
@testable import ViraMatnCore

@Suite("UpdateChecker Tests")
struct UpdateCheckerTests {
    @Test("Parses and compares semantic versions cleanly")
    func parsesAndComparesVersions() {
        let v1 = AppVersion(parsing: "v1.0.0")
        let v1Alt = AppVersion(parsing: "1.0")
        let v12 = AppVersion(parsing: "1.2.0")
        let v110 = AppVersion(parsing: "v1.10.0-beta.1")

        #expect(v1 != nil)
        #expect(v1 == v1Alt)
        #expect(v1! < v12!)
        #expect(v12! < v110!)
        #expect(AppVersion(parsing: "invalid") == nil)
    }

    @Test("Detects newer GitHub release and prefers dmg or zip asset URL")
    func parsesNewerReleaseWithPreferredAsset() throws {
        let json = """
        {
          "tag_name": "v1.2.0",
          "name": "ViraMatn 1.2.0",
          "body": "- Faster AX capture\\n- Inline prompt editor",
          "html_url": "https://github.com/nimaebra/viramatn/releases/tag/v1.2.0",
          "draft": false,
          "prerelease": false,
          "published_at": "2026-12-15T10:00:00Z",
          "assets": [
            {
              "name": "ViraMatn-1.2.0.zip",
              "browser_download_url": "https://github.com/nimaebra/viramatn/releases/download/v1.2.0/ViraMatn-1.2.0.zip"
            },
            {
              "name": "ViraMatn-1.2.0.dmg",
              "browser_download_url": "https://github.com/nimaebra/viramatn/releases/download/v1.2.0/ViraMatn-1.2.0.dmg"
            }
          ]
        }
        """

        let status = try UpdateChecker.parseLatestRelease(
            data: Data(json.utf8),
            currentVersion: "1.0.0"
        )
        guard case .updateAvailable(let info) = status else {
            Issue.record("Expected updateAvailable status")
            return
        }
        #expect(info.tagName == "v1.2.0")
        #expect(info.downloadURL?.absoluteString.hasSuffix(".dmg") == true)
        #expect(info.preferredOpenURL.absoluteString.hasSuffix(".dmg") == true)
    }

    @Test("Accepts download links only from github.com")
    func rejectsForeignLinks() throws {
        func release(page: String, file: String) -> Data {
            Data("""
            {"tag_name": "v9.0.0", "html_url": "\(page)",
             "assets": [{"name": "ViraMatn-9.0.0-macOS.dmg", "browser_download_url": "\(file)"}]}
            """.utf8)
        }
        let page = "https://github.com/nimaebra/viramatn/releases/tag/v9.0.0"
        for file in ["https://example.com/a.dmg", "http://github.com/a.dmg", "https://github.com@example.com/a.dmg"] {
            let status = try UpdateChecker.parseLatestRelease(data: release(page: page, file: file), currentVersion: "1.0.0")
            guard case .updateAvailable(let info) = status else {
                Issue.record("Expected an update")
                return
            }
            #expect(info.downloadURL == nil && info.preferredOpenURL.absoluteString == page)
        }
        #expect(throws: UpdateCheckerError.invalidReleasePayload) {
            try UpdateChecker.parseLatestRelease(
                data: release(page: "https://example.com", file: "https://github.com/a.dmg"),
                currentVersion: "1.0.0"
            )
        }
    }

    @Test("Reports up-to-date when release version matches or is older")
    func reportsUpToDate() throws {
        let json = """
        {
          "tag_name": "v1.0.0",
          "name": "ViraMatn 1.0.0",
          "body": "",
          "html_url": "https://github.com/nimaebra/viramatn/releases/tag/v1.0.0",
          "draft": false,
          "assets": []
        }
        """
        let status = try UpdateChecker.parseLatestRelease(
            data: Data(json.utf8),
            currentVersion: "1.0.0"
        )
        #expect(status == .upToDate(currentVersion: "1.0.0"))
    }

    @Test("Ignores extension zip assets in favor of macOS zip when no dmg exists")
    func skipsExtensionZipAsset() throws {
        let json = """
        {
          "tag_name": "v1.2.0",
          "name": "ViraMatn 1.2.0",
          "body": "",
          "html_url": "https://github.com/nimaebra/viramatn/releases/tag/v1.2.0",
          "draft": false,
          "prerelease": false,
          "assets": [
            {
              "name": "ViraMatn-Extension-1.2.0.zip",
              "browser_download_url": "https://github.com/nimaebra/viramatn/releases/download/v1.2.0/ViraMatn-Extension-1.2.0.zip"
            },
            {
              "name": "ViraMatn-1.2.0-macOS.zip",
              "browser_download_url": "https://github.com/nimaebra/viramatn/releases/download/v1.2.0/ViraMatn-1.2.0-macOS.zip"
            }
          ]
        }
        """

        let status = try UpdateChecker.parseLatestRelease(
            data: Data(json.utf8),
            currentVersion: "1.0.0"
        )
        guard case .updateAvailable(let info) = status else {
            Issue.record("Expected updateAvailable status")
            return
        }
        #expect(info.downloadURL?.absoluteString.hasSuffix("ViraMatn-1.2.0-macOS.zip") == true)
    }

    @Test("Ignores prereleases when checking latest release")
    func ignoresPrereleases() throws {
        let json = """
        {
          "tag_name": "v1.3.0-beta.1",
          "name": "ViraMatn 1.3.0-beta.1",
          "body": "",
          "html_url": "https://github.com/nimaebra/viramatn/releases/tag/v1.3.0-beta.1",
          "draft": false,
          "prerelease": true,
          "assets": []
        }
        """
        let status = try UpdateChecker.parseLatestRelease(
            data: Data(json.utf8),
            currentVersion: "1.0.0"
        )
        #expect(status == .noReleasesPublished)
    }
}
