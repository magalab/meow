import AppKit
import Foundation
import Testing
#if MEOW_VOICE
@testable import Miao
#else
@testable import Meow
#endif

@Suite("ColorPickerTests")
struct ColorPickerTests {
    @Test("SampledColor formats HEX, RGB, HSL, and SwiftUI values accurately")
    func formatsColorRepresentations() {
        let orange = SampledColor(red: 1.0, green: 107.0 / 255.0, blue: 53.0 / 255.0)
        #expect(orange.hexString == "#FF6B35")
        #expect(orange.rgbString == "rgb(255, 107, 53)")
        #expect(orange.hslString == "hsl(16, 100%, 60%)")
        #expect(orange.swiftUIString == "Color(red: 1.000, green: 0.420, blue: 0.208)")

        let black = SampledColor(red: 0, green: 0, blue: 0)
        #expect(black.hexString == "#000000")
        #expect(black.rgbString == "rgb(0, 0, 0)")
        #expect(black.hslString == "hsl(0, 0%, 0%)")
    }

    @Test("SampledColorHistoryStore deduplicates, preserves recency, and caps count")
    func historyStoreDeduplicatesAndCaps() throws {
        let suiteName = "ColorPickerTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = SampledColorHistoryStore(defaults: defaults, maximumCount: 3)
        let red = SampledColor(red: 1, green: 0, blue: 0)
        let green = SampledColor(red: 0, green: 1, blue: 0)
        let blue = SampledColor(red: 0, green: 0, blue: 1)
        let white = SampledColor(red: 1, green: 1, blue: 1)

        _ = store.record(red)
        _ = store.record(green)
        _ = store.record(blue)
        let afterDuplicate = store.record(red)
        #expect(afterDuplicate.map(\.hexString) == ["#FF0000", "#0000FF", "#00FF00"])

        let afterOverflow = store.record(white)
        #expect(afterOverflow.map(\.hexString) == ["#FFFFFF", "#FF0000", "#0000FF"])
        #expect(store.load().count == 3)
    }
}
