import Foundation

/// Lightweight, Spotlight-free local file searcher with a short-lived in-memory snapshot.
/// Never maintains a background file watcher or disk index; releases memory when idle.
public actor LocalFileSearchService {
    private static let skippedDirectoryNames: Set<String> = [
        ".git",
        ".build",
        ".next",
        ".cache",
        ".Trash",
        ".venv",
        "venv",
        "node_modules",
        "DerivedData",
        "Pods",
        "target",
        "dist",
        "build",
        "vendor",
        "__pycache__",
    ]

    private var roots: [URL]
    private let homePath: String
    private var maxDepth: Int
    private let maxIndexedEntries: Int
    private let cacheTTL: TimeInterval

    private var cachedEntries: [FileEntry] = []
    private var cachedAt: Date?

    public init(
        roots: [URL]? = nil,
        homePath: String = NSHomeDirectory(),
        maxDepth: Int = 4,
        maxIndexedEntries: Int = 15_000,
        cacheTTL: TimeInterval = 30
    ) {
        if let roots {
            self.roots = roots
        } else {
            let home = URL(fileURLWithPath: homePath, isDirectory: true)
            self.roots = [
                home.appendingPathComponent("Desktop", isDirectory: true),
                home.appendingPathComponent("Downloads", isDirectory: true),
                home.appendingPathComponent("Documents", isDirectory: true),
            ]
        }
        self.homePath = homePath
        self.maxDepth = max(1, maxDepth)
        self.maxIndexedEntries = max(100, maxIndexedEntries)
        self.cacheTTL = cacheTTL
    }

    /// Parses a launcher query into a file search payload when prefixed with `f ` or `file `.
    /// Returns `nil` for normal launcher queries.
    public static func extractFileQuery(from rawQuery: String) -> String? {
        let trimmedLeading = rawQuery.drop(while: \.isWhitespace)
        let lowered = trimmedLeading.lowercased()
        if lowered.hasPrefix("f ") {
            return String(trimmedLeading.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if lowered.hasPrefix("file ") {
            return String(trimmedLeading.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    public func search(query: String, limit: Int = 15) -> [FileEntry] {
        let entries = loadSnapshotIfNeeded()
        guard !entries.isEmpty else { return [] }

        let tokens = query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)

        if tokens.isEmpty {
            return Array(entries.sorted { $0.modifiedAt > $1.modifiedAt }.prefix(limit))
        }

        let scored: [(entry: FileEntry, score: Int)] = entries.compactMap { entry in
            let loweredName = entry.name.lowercased()
            let loweredDir = entry.displayDirectory.lowercased()
            var totalScore = 0

            for token in tokens {
                if loweredName == token {
                    totalScore += 180
                } else if loweredName.hasPrefix(token) {
                    totalScore += 140
                } else if loweredName.contains(token) {
                    totalScore += 110
                } else if let fuzzy = LauncherSearchScorer.scoreIfMatching(text: loweredName, query: token) {
                    totalScore += min(fuzzy, 95)
                } else if loweredDir.contains(token) {
                    totalScore += 45
                } else {
                    return nil
                }
            }

            return (entry, totalScore)
        }

        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score {
                    return lhs.score > rhs.score
                }
                if lhs.entry.modifiedAt != rhs.entry.modifiedAt {
                    return lhs.entry.modifiedAt > rhs.entry.modifiedAt
                }
                return lhs.entry.name.localizedStandardCompare(rhs.entry.name) == .orderedAscending
            }
            .prefix(limit)
            .map(\.entry)
    }

    public func clearCache() {
        cachedEntries = []
        cachedAt = nil
    }

    public func configure(roots: [URL], maxDepth: Int) {
        let clampedDepth = max(1, min(maxDepth, 6))
        guard self.roots != roots || self.maxDepth != clampedDepth else { return }
        self.roots = roots
        self.maxDepth = clampedDepth
        clearCache()
    }

    private func loadSnapshotIfNeeded() -> [FileEntry] {
        let now = Date()
        if let cachedAt,
           !cachedEntries.isEmpty,
           now.timeIntervalSince(cachedAt) < cacheTTL
        {
            return cachedEntries
        }

        let scanned = scanRoots()
        cachedEntries = scanned
        cachedAt = now
        return scanned
    }

    private func scanRoots() -> [FileEntry] {
        let fileManager = FileManager.default
        let resourceKeys: Set<URLResourceKey> = [
            .isDirectoryKey,
            .contentModificationDateKey,
            .isPackageKey,
        ]
        var collected: [FileEntry] = []
        var seenPaths = Set<String>()

        for root in roots {
            guard collected.count < maxIndexedEntries else { break }
            let standardizedRoot = root.standardizedFileURL
            let rootDepth = standardizedRoot.pathComponents.count

            guard let enumerator = fileManager.enumerator(
                at: standardizedRoot,
                includingPropertiesForKeys: Array(resourceKeys),
                options: [.skipsHiddenFiles, .skipsPackageDescendants],
                errorHandler: { _, _ in true }
            ) else {
                continue
            }

            while let next = enumerator.nextObject() as? URL {
                if Task.isCancelled || collected.count >= maxIndexedEntries {
                    break
                }

                let standardized = next.standardizedFileURL
                let name = standardized.lastPathComponent
                let values = try? standardized.resourceValues(forKeys: resourceKeys)
                let isPackage = values?.isPackage ?? false
                let isDirectory = (values?.isDirectory ?? false) && !isPackage
                let relativeDepth = standardized.pathComponents.count - rootDepth

                if isDirectory && Self.skippedDirectoryNames.contains(name) {
                    enumerator.skipDescendants()
                    continue
                }

                if relativeDepth > maxDepth {
                    if isDirectory {
                        enumerator.skipDescendants()
                    }
                    continue
                }

                if isDirectory && relativeDepth == maxDepth {
                    enumerator.skipDescendants()
                }

                let path = standardized.path
                guard seenPaths.insert(path).inserted else { continue }

                let parentPath = standardized.deletingLastPathComponent().path
                let displayDir = Self.shortenedDirectory(parentPath, homePath: homePath)
                let modifiedAt = values?.contentModificationDate ?? .distantPast

                collected.append(
                    FileEntry(
                        path: path,
                        name: name,
                        displayDirectory: displayDir,
                        isDirectory: isDirectory,
                        modifiedAt: modifiedAt
                    )
                )
            }
        }

        return collected
    }

    private static func shortenedDirectory(_ path: String, homePath: String) -> String {
        if path == homePath {
            return "~"
        }
        if path.hasPrefix(homePath + "/") {
            return "~" + path.dropFirst(homePath.count)
        }
        return path
    }
}
