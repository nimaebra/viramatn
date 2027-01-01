import Foundation

public struct AppVersion: Comparable, Equatable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init(major: Int, minor: Int, patch: Int) {
        self.major = max(0, major)
        self.minor = max(0, minor)
        self.patch = max(0, patch)
    }

    public init?(parsing raw: String) {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("v") || cleaned.hasPrefix("V") {
            cleaned = String(cleaned.dropFirst())
        }
        if let dashIndex = cleaned.firstIndex(of: "-") {
            cleaned = String(cleaned[..<dashIndex])
        }
        if let plusIndex = cleaned.firstIndex(of: "+") {
            cleaned = String(cleaned[..<plusIndex])
        }
        let parts = cleaned.split(separator: ".").map(String.init)
        guard !parts.isEmpty, parts.count <= 4 else {
            return nil
        }
        var numbers: [Int] = []
        for part in parts {
            guard let num = Int(part), num >= 0 else {
                return nil
            }
            numbers.append(num)
        }
        self.major = numbers[0]
        self.minor = numbers.count > 1 ? numbers[1] : 0
        self.patch = numbers.count > 2 ? numbers[2] : 0
    }

    public var description: String {
        "\(major).\(minor).\(patch)"
    }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

public struct ReleaseUpdateInfo: Equatable, Sendable {
    public let version: AppVersion
    public let tagName: String
    public let title: String
    public let releaseNotes: String
    public let htmlURL: URL
    public let downloadURL: URL?
    public let publishedAt: String?

    public init(
        version: AppVersion,
        tagName: String,
        title: String,
        releaseNotes: String,
        htmlURL: URL,
        downloadURL: URL?,
        publishedAt: String?
    ) {
        self.version = version
        self.tagName = tagName
        self.title = title
        self.releaseNotes = releaseNotes
        self.htmlURL = htmlURL
        self.downloadURL = downloadURL
        self.publishedAt = publishedAt
    }

    public var preferredOpenURL: URL {
        downloadURL ?? htmlURL
    }
}

public enum UpdateCheckStatus: Equatable, Sendable {
    case idle
    case checking
    case upToDate(currentVersion: String)
    case noReleasesPublished
    case updateAvailable(ReleaseUpdateInfo)
    case error(String)
}

public enum UpdateCheckerError: Error, LocalizedError, Equatable {
    case invalidRepositorySlug
    case invalidReleasePayload

    public var errorDescription: String? {
        switch self {
        case .invalidRepositorySlug:
            "Invalid GitHub repository slug."
        case .invalidReleasePayload:
            "Could not parse GitHub release metadata."
        }
    }
}

public struct UpdateChecker: Sendable {
    public static let defaultRepositorySlug = "nimaebra/viramatn"

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public static func configuredRepositorySlug(bundle: Bundle = .main) -> String {
        let raw = bundle.object(forInfoDictionaryKey: "ViraMatnGitHubRepository") as? String
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? defaultRepositorySlug : trimmed
    }

    public static func currentAppVersion(bundle: Bundle = .main) -> String {
        let raw = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "1.0.0" : trimmed
    }

    public static func parseLatestRelease(data: Data, currentVersion: String) throws -> UpdateCheckStatus {
        let payload: GitHubReleasePayload
        do {
            payload = try JSONDecoder().decode(GitHubReleasePayload.self, from: data)
        } catch {
            throw UpdateCheckerError.invalidReleasePayload
        }

        if payload.draft == true || payload.prerelease == true {
            return .noReleasesPublished
        }

        guard let latestVersion = AppVersion(parsing: payload.tag_name),
              let htmlURL = gitHubURL(payload.html_url) else {
            throw UpdateCheckerError.invalidReleasePayload
        }

        let current = AppVersion(parsing: currentVersion) ?? AppVersion(major: 1, minor: 0, patch: 0)
        guard latestVersion > current else {
            return .upToDate(currentVersion: currentVersion)
        }

        let extensionAssetKeywords = ["extension", "chrome", "edge", "brave", "firefox"]
        let preferredAsset = payload.assets?.first(where: { asset in
            asset.name.lowercased().hasSuffix(".dmg")
        }) ?? payload.assets?.first(where: { asset in
            let lower = asset.name.lowercased()
            return lower.hasSuffix(".zip") && !extensionAssetKeywords.contains(where: { lower.contains($0) })
        })
        let downloadURL = preferredAsset.flatMap { gitHubURL($0.browser_download_url) }

        let info = ReleaseUpdateInfo(
            version: latestVersion,
            tagName: payload.tag_name,
            title: payload.name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                ? payload.name!.trimmingCharacters(in: .whitespacesAndNewlines)
                : payload.tag_name,
            releaseNotes: payload.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            htmlURL: htmlURL,
            downloadURL: downloadURL,
            publishedAt: payload.published_at
        )
        return .updateAvailable(info)
    }

    /// The app opens these links for the user, so only GitHub's own pages are accepted.
    private static func gitHubURL(_ string: String) -> URL? {
        guard let url = URL(string: string), url.scheme == "https", url.host() == "github.com",
              url.user() == nil, url.port == nil else { return nil }
        return url
    }

    public func checkForUpdates(
        currentVersion: String = UpdateChecker.currentAppVersion(),
        repositorySlug: String = UpdateChecker.configuredRepositorySlug()
    ) async -> UpdateCheckStatus {
        let trimmedSlug = repositorySlug.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedSlug.contains("/"),
              let url = URL(string: "https://api.github.com/repos/\(trimmedSlug)/releases/latest") else {
            return .error(UpdateCheckerError.invalidRepositorySlug.localizedDescription)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("ViraMatn/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .error("Invalid HTTP response.")
            }
            if http.statusCode == 404 {
                return .noReleasesPublished
            }
            guard (200...299).contains(http.statusCode) else {
                return .error("HTTP \(http.statusCode)")
            }
            return try Self.parseLatestRelease(data: data, currentVersion: currentVersion)
        } catch {
            return .error(error.localizedDescription)
        }
    }
}

private struct GitHubReleasePayload: Decodable {
    struct Asset: Decodable {
        let name: String
        let browser_download_url: String
    }

    let tag_name: String
    let name: String?
    let body: String?
    let html_url: String
    let draft: Bool?
    let prerelease: Bool?
    let published_at: String?
    let assets: [Asset]?
}
