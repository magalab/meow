import Foundation
import Testing
@testable import MeowLauncher

struct LocalFileSearchServiceTests {
    @Test func extractFileQueryRecognizesPrefixesOnly() {
        #expect(LocalFileSearchService.extractFileQuery(from: "f ") == "")
        #expect(LocalFileSearchService.extractFileQuery(from: "f resume pdf") == "resume pdf")
        #expect(LocalFileSearchService.extractFileQuery(from: "FILE budget") == "budget")
        #expect(LocalFileSearchService.extractFileQuery(from: "  f notes  ") == "notes")

        #expect(LocalFileSearchService.extractFileQuery(from: "finder") == nil)
        #expect(LocalFileSearchService.extractFileQuery(from: "f") == nil)
        #expect(LocalFileSearchService.extractFileQuery(from: "safari") == nil)
    }

    @Test func searchFindsFilesSkipsNoiseDirsAndSupportsMultiTokenQueries() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(
            "Meow-LocalFileSearch-Test-\(UUID().uuidString)",
            isDirectory: true
        )
        defer { try? fm.removeItem(at: root) }

        let docs = root.appendingPathComponent("Documents", isDirectory: true)
        let work = docs.appendingPathComponent("Work", isDirectory: true)
        let nodeModules = work.appendingPathComponent("node_modules", isDirectory: true)
        try fm.createDirectory(at: nodeModules, withIntermediateDirectories: true)

        let resume = work.appendingPathComponent("2026_Resume.pdf")
        let notes = docs.appendingPathComponent("meeting-notes.md")
        let ignored = nodeModules.appendingPathComponent("2026_Resume_ignored.pdf")

        try Data("pdf".utf8).write(to: resume)
        try Data("md".utf8).write(to: notes)
        try Data("ignored".utf8).write(to: ignored)

        let service = LocalFileSearchService(roots: [docs], homePath: root.path)

        let pdfResults = await service.search(query: "resume pdf")
        #expect(pdfResults.map(\.name) == ["2026_Resume.pdf"])
        #expect(pdfResults.first?.displayDirectory == "~/Documents/Work")

        let allResults = await service.search(query: "")
        let names = Set(allResults.map(\.name))
        #expect(names.contains("2026_Resume.pdf"))
        #expect(names.contains("meeting-notes.md"))
        #expect(!names.contains("2026_Resume_ignored.pdf"))
        #expect(!names.contains("node_modules"))

        await service.clearCache()
    }
}
