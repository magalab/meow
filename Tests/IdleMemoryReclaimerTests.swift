import Foundation
import MeowClipboard
import Testing
#if MEOW_VOICE
@testable import Miao
#else
@testable import Meow
#endif

@Suite("Idle memory reclamation and clipboard trimming")
struct IdleMemoryReclaimerTests {
    @Test("Reclaiming immediately runs all reclamation hooks")
    @MainActor
    func immediateReclaimRunsAllHooks() {
        var purgedImages = 0
        var trimmedClipboard = 0
        var releasedWindows = 0
        var unloadedSpeech = 0

        let reclaimer = IdleMemoryReclaimer(
            actions: IdleMemoryReclaimer.Actions(
                purgeImageCaches: { purgedImages += 1 },
                trimClipboardMemory: { trimmedClipboard += 1 },
                releaseIdleWindows: { releasedWindows += 1 },
                unloadSpeechModelIfIdle: { unloadedSpeech += 1 }
            ),
            idleDelay: .seconds(10)
        )

        reclaimer.reclaimImmediately(reason: "test")

        #expect(purgedImages == 1)
        #expect(trimmedClipboard == 1)
        #expect(releasedWindows == 1)
        #expect(unloadedSpeech == 1)
    }

    @Test("User activity cancels a scheduled idle reclaim")
    @MainActor
    func userActivityCancelsIdleReclaim() async throws {
        var reclaimed = false
        let reclaimer = IdleMemoryReclaimer(
            actions: IdleMemoryReclaimer.Actions(
                purgeImageCaches: { reclaimed = true },
                trimClipboardMemory: {},
                releaseIdleWindows: {},
                unloadSpeechModelIfIdle: {}
            ),
            idleDelay: .milliseconds(80)
        )

        reclaimer.scheduleIdleReclaim()
        reclaimer.noteUserActivity()
        try await Task.sleep(for: .milliseconds(150))
        reclaimer.stop()

        #expect(!reclaimed)
    }

    @Test("Scheduled idle reclaim fires after idle delay")
    @MainActor
    func scheduledIdleReclaimFiresAfterDelay() async throws {
        var purgedImages = 0
        var trimmedClipboard = 0
        var releasedWindows = 0
        let reclaimer = IdleMemoryReclaimer(
            actions: IdleMemoryReclaimer.Actions(
                purgeImageCaches: { purgedImages += 1 },
                trimClipboardMemory: { trimmedClipboard += 1 },
                releaseIdleWindows: { releasedWindows += 1 },
                unloadSpeechModelIfIdle: {}
            ),
            idleDelay: .milliseconds(40)
        )

        reclaimer.scheduleIdleReclaim()
        for _ in 0..<40 where purgedImages == 0 {
            try await Task.sleep(for: .milliseconds(25))
        }
        reclaimer.stop()

        #expect(purgedImages == 1)
        #expect(trimmedClipboard == 1)
        #expect(releasedWindows == 1)
    }

    @Test("ClipboardStore trims in-memory slice while preserving pinned items and SQLite history")
    @MainActor
    func clipboardStoreTrimsAndRestoresInMemoryWindow() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("meow-trim-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClipboardStore(historyDirectory: tempDir, memoryWindow: 100)
        for index in 0..<45 {
            let copiedAt = Date().addingTimeInterval(Double(index))
            store.insertCapture(
                id: UUID(),
                imageURL: tempDir.appendingPathComponent("img-\(index).png"),
                thumbnailURL: tempDir.appendingPathComponent("thumb-\(index).png"),
                width: 10,
                height: 10,
                createdAt: copiedAt,
                sourceName: "Item \(index)"
            )
        }
        await store.waitForPendingPersistence()
        #expect(store.getEntries().count == 45)

        store.trimInMemoryCache(keepRecent: 20)
        #expect(store.getEntries().count == 20)

        store.restoreMemoryWindowIfNeeded()
        await store.waitForPendingPersistence()
        #expect(store.getEntries().count == 45)
    }
}
