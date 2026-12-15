import Foundation

struct ScratchpadSnapshot: Codable, Equatable, Sendable {
    var selectedSlot: Int
    var slots: [String]

    static let slotCount = 5

    static let empty = ScratchpadSnapshot(
        selectedSlot: 0,
        slots: Array(repeating: "", count: slotCount)
    )

    var normalized: ScratchpadSnapshot {
        var adjusted = slots
        if adjusted.count < Self.slotCount {
            adjusted.append(contentsOf: Array(repeating: "", count: Self.slotCount - adjusted.count))
        } else if adjusted.count > Self.slotCount {
            adjusted = Array(adjusted.prefix(Self.slotCount))
        }
        let clampedSlot = min(max(selectedSlot, 0), Self.slotCount - 1)
        return ScratchpadSnapshot(selectedSlot: clampedSlot, slots: adjusted)
    }
}

@MainActor
final class ScratchpadStore: ObservableObject {
    @Published private(set) var snapshot: ScratchpadSnapshot

    private let fileURL: URL
    private var saveTask: Task<Void, Never>?

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        self.snapshot = Self.loadFromDisk(at: self.fileURL)
    }

    var selectedSlot: Int {
        snapshot.selectedSlot
    }

    var currentText: String {
        snapshot.slots[snapshot.selectedSlot]
    }

    func hasContent(in slot: Int) -> Bool {
        guard snapshot.slots.indices.contains(slot) else { return false }
        return !snapshot.slots[slot].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func selectSlot(_ index: Int) {
        let clamped = min(max(index, 0), ScratchpadSnapshot.slotCount - 1)
        guard snapshot.selectedSlot != clamped else { return }
        snapshot.selectedSlot = clamped
        scheduleSave()
    }

    func updateCurrentText(_ text: String) {
        let index = snapshot.selectedSlot
        guard snapshot.slots[index] != text else { return }
        snapshot.slots[index] = text
        scheduleSave()
    }

    func flush() {
        saveTask?.cancel()
        saveTask = nil
        persistSnapshot(snapshot)
    }

    func reloadFromDisk() {
        snapshot = Self.loadFromDisk(at: fileURL)
    }

    /// Formats the current text as pretty-printed JSON if valid; returns the formatted string on success.
    func prettifiedJSONIfValid() -> String? {
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              JSONSerialization.isValidJSONObject(object),
              let prettyData = try? JSONSerialization.data(
                  withJSONObject: object,
                  options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
              ),
              let prettyString = String(data: prettyData, encoding: .utf8)
        else { return nil }
        return prettyString
    }

    private func scheduleSave() {
        saveTask?.cancel()
        let pending = snapshot
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let self else { return }
            self.persistSnapshot(pending)
        }
    }

    private func persistSnapshot(_ snapshot: ScratchpadSnapshot) {
        let directory = fileURL.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(snapshot.normalized)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            MeowLog.app.error("Failed to save scratchpad: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func loadFromDisk(at url: URL) -> ScratchpadSnapshot {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(ScratchpadSnapshot.self, from: data)
        else { return .empty }
        return decoded.normalized
    }

    private static func defaultFileURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("Meow", isDirectory: true)
            .appendingPathComponent("Scratchpad", isDirectory: true)
            .appendingPathComponent("slots.json")
    }
}
