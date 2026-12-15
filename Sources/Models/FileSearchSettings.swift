import Foundation

struct FileSearchSettings: Codable, Equatable, Sendable {
    var enabled: Bool
    var directories: [String]
    var maxDepth: Int

    static let defaultDirectories: [String] = [
        "~/Desktop",
        "~/Downloads",
        "~/Documents",
    ]

    static let `default` = FileSearchSettings(
        enabled: true,
        directories: defaultDirectories,
        maxDepth: 4
    )

    init(
        enabled: Bool = true,
        directories: [String] = defaultDirectories,
        maxDepth: Int = 4
    ) {
        self.enabled = enabled
        self.directories = Self.normalizedDirectories(directories)
        self.maxDepth = min(max(maxDepth, 1), 6)
    }

    private enum CodingKeys: String, CodingKey {
        case enabled
        case directories
        case maxDepth
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Self.default
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? defaults.enabled
        if let decodedDirs = try container.decodeIfPresent([String].self, forKey: .directories) {
            directories = Self.normalizedDirectories(decodedDirs)
        } else {
            directories = defaults.directories
        }
        let decodedDepth = try container.decodeIfPresent(Int.self, forKey: .maxDepth) ?? defaults.maxDepth
        maxDepth = min(max(decodedDepth, 1), 6)
    }

    func resolvedRootURLs(homePath: String = NSHomeDirectory()) -> [URL] {
        directories.map { entry in
            let expanded: String
            if entry == "~" {
                expanded = homePath
            } else if entry.hasPrefix("~/") {
                expanded = homePath + String(entry.dropFirst())
            } else {
                expanded = entry
            }
            return URL(fileURLWithPath: expanded, isDirectory: true).standardizedFileURL
        }
    }

    static func shortenedPath(_ path: String, homePath: String = NSHomeDirectory()) -> String {
        let standardized = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL.path
        if standardized == homePath {
            return "~"
        }
        if standardized.hasPrefix(homePath + "/") {
            return "~" + standardized.dropFirst(homePath.count)
        }
        return standardized
    }

    static func normalizedDirectories(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for entry in raw {
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
        }
        return result
    }
}
