import Foundation
import Testing
#if MEOW_VOICE
@testable import Miao
#else
@testable import Meow
#endif

@Suite("ScratchpadTests")
struct ScratchpadTests {
    @Test("ScratchpadSettings clamps font size and round-trips through JSON")
    func settingsRoundTrip() throws {
        let original = ScratchpadSettings(
            enabled: true,
            hotkeyKeyCode: 45,
            hotkeyModifiers: 2048,
            fontSize: 99,
            useMonospacedFont: false
        )
        #expect(original.fontSize == 22)

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(ScratchpadSettings.self, from: data)
        #expect(decoded == original)
    }

    @Test("ScratchpadStore persists across 5 slots and restores cleanly after reload")
    @MainActor
    func persistsAndRestoresSlots() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MeowScratchpadTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let fileURL = tempDir.appendingPathComponent("slots.json")

        let store = ScratchpadStore(fileURL: fileURL)
        store.updateCurrentText("first slot note")
        store.selectSlot(2)
        store.updateCurrentText("{\"b\":2,\"a\":1}")
        store.flush()

        let reloaded = ScratchpadStore(fileURL: fileURL)
        #expect(reloaded.selectedSlot == 2)
        #expect(reloaded.currentText == "{\"b\":2,\"a\":1}")
        #expect(reloaded.hasContent(in: 0))
        #expect(!reloaded.hasContent(in: 1))
        #expect(reloaded.hasContent(in: 2))

        let pretty = try #require(reloaded.prettifiedJSONIfValid())
        #expect(pretty.contains("\"a\" : 1"))
        #expect(pretty.contains("\"b\" : 2"))
    }
}
