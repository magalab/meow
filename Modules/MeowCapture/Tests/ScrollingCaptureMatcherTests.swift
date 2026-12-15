import AppKit
import CoreGraphics
@testable import MeowCapture
import Testing

struct ScrollingCaptureMatcherTests {
    @Test("Scrolling capture recognizes identical settled frames")
    func recognizesIdenticalSettledFrames() throws {
        let image = try makeScrollingSourceImage(width: 180, height: 220)
        #expect(ScrollingCaptureMatcher.framesAreStable(image, image))
    }

    @Test("Scrolling capture rejects featureless content")
    func rejectsFeaturelessContent() throws {
        let first = try makeSolidImage(width: 180, height: 220)
        let second = try makeSolidImage(width: 180, height: 220)
        #expect(ScrollingCaptureMatcher.match(previous: first, current: second) == nil)
    }

    @Test("Scrolling capture matches a known downward content offset")
    func matchesKnownDownwardOffset() throws {
        let source = try makeScrollingSourceImage(width: 220, height: 360)
        let viewportHeight = 180
        let expectedOffset = 48
        let previous = try #require(source.cropping(to: CGRect(
            x: 0,
            y: 0,
            width: source.width,
            height: viewportHeight
        )))
        let current = try #require(source.cropping(to: CGRect(
            x: 0,
            y: expectedOffset,
            width: source.width,
            height: viewportHeight
        )))

        let match = try #require(ScrollingCaptureMatcher.match(previous: previous, current: current))
        #expect(abs(match.verticalOffset - expectedOffset) <= 2)
        #expect(match.confidence > 0.5)
    }

    @Test("Pixel fallback matches a known downward content offset")
    func pixelFallbackMatchesKnownDownwardOffset() throws {
        let source = try makeScrollingSourceImage(width: 220, height: 360)
        let previous = try #require(source.cropping(to: CGRect(
            x: 0,
            y: 0,
            width: source.width,
            height: 180
        )))
        let current = try #require(source.cropping(to: CGRect(
            x: 0,
            y: 48,
            width: source.width,
            height: 180
        )))

        let match = try #require(ScrollingCaptureMatcher.matchUsingPixelFallback(
            previous: previous,
            current: current
        ))
        #expect(abs(match.verticalOffset - 48) <= 2)
        #expect(match.confidence > 0.5)
    }

    @Test("Scrolling capture detects a fixed top header")
    func detectsFixedTopHeader() throws {
        let source = try makeScrollingSourceImage(width: 220, height: 360)
        let previous = try makeScrollingViewport(
            source: source,
            offset: 0,
            height: 180,
            frozenHeaderHeight: 24
        )
        let current = try makeScrollingViewport(
            source: source,
            offset: 48,
            height: 180,
            frozenHeaderHeight: 24
        )

        let detected = ScrollingCaptureMatcher.frozenHeaderHeight(
            previous: previous,
            current: current
        )
        #expect((20 ... 28).contains(detected))
        let match = try #require(ScrollingCaptureMatcher.match(
            previous: previous,
            current: current,
            frozenHeaderHeight: detected
        ))
        #expect(abs(match.verticalOffset - 48) <= 2)
    }

    @Test("Scrolling capture detects a fixed bottom footer and matches offset")
    func detectsFixedBottomFooter() throws {
        let source = try makeScrollingSourceImage(width: 220, height: 360)
        let previous = try makeScrollingViewportWithFooter(
            source: source,
            offset: 0,
            height: 180,
            frozenFooterHeight: 26
        )
        let current = try makeScrollingViewportWithFooter(
            source: source,
            offset: 48,
            height: 180,
            frozenFooterHeight: 26
        )

        let detectedFooter = ScrollingCaptureMatcher.frozenFooterHeight(
            previous: previous,
            current: current
        )
        #expect((22 ... 30).contains(detectedFooter))
        let match = try #require(ScrollingCaptureMatcher.match(
            previous: previous,
            current: current,
            frozenFooterHeight: detectedFooter
        ))
        #expect(abs(match.verticalOffset - 48) <= 1)
    }

    @Test("Scrolling capture rejects unrelated frames instead of stitching misaligned content")
    func rejectsUnrelatedFrames() throws {
        let first = try makeScrollingSourceImage(width: 200, height: 180)
        let second = try makeInvertedPatternImage(width: 200, height: 180)
        #expect(ScrollingCaptureMatcher.match(previous: first, current: second) == nil)
    }

    @Test("Static structured left sidebar is excluded from matching and marked for cropping")
    func detectsStructuredLeftSidebarAndMatchesRightPane() throws {
        let source = try makeScrollingSourceImage(width: 240, height: 420)
        let sidebarWidth = 72
        let previous = try makeViewportWithLeftSidebar(
            source: source,
            offset: 0,
            height: 200,
            sidebarWidth: sidebarWidth,
            structured: true
        )
        let current = try makeViewportWithLeftSidebar(
            source: source,
            offset: 56,
            height: 200,
            sidebarWidth: sidebarWidth,
            structured: true
        )

        let margins = ScrollingCaptureMatcher.staticHorizontalMargins(
            previous: previous,
            current: current
        )
        #expect(margins.matchLeft >= sidebarWidth - 2)
        #expect((sidebarWidth - 4 ... sidebarWidth + 6).contains(margins.cropLeft))

        let match = try #require(ScrollingCaptureMatcher.match(
            previous: previous,
            current: current,
            horizontalMargins: margins
        ))
        #expect(abs(match.verticalOffset - 56) <= 1)
    }

    @Test("Solid-color margins on centered content are preserved and not cropped")
    func preservesSolidColorMarginsWithoutCropping() throws {
        let source = try makeScrollingSourceImage(width: 240, height: 420)
        let marginWidth = 64
        let previous = try makeViewportWithLeftSidebar(
            source: source,
            offset: 0,
            height: 200,
            sidebarWidth: marginWidth,
            structured: false
        )
        let current = try makeViewportWithLeftSidebar(
            source: source,
            offset: 52,
            height: 200,
            sidebarWidth: marginWidth,
            structured: false
        )

        let margins = ScrollingCaptureMatcher.staticHorizontalMargins(
            previous: previous,
            current: current
        )
        #expect(margins.cropLeft == 0)
        #expect(margins.cropRight == 0)

        let match = try #require(ScrollingCaptureMatcher.match(
            previous: previous,
            current: current,
            horizontalMargins: margins
        ))
        #expect(abs(match.verticalOffset - 52) <= 1)
    }
}

private func makeSolidImage(width: Int, height: Int) throws -> CGImage {
    let context = try #require(CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.setFillColor(NSColor.white.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return try #require(context.makeImage())
}

private func makeScrollingSourceImage(width: Int, height: Int) throws -> CGImage {
    let context = try #require(CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.setFillColor(NSColor.white.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    for y in stride(from: 0, to: height, by: 12) {
        let hue = CGFloat((y / 12) % 11) / 11
        context.setFillColor(NSColor(calibratedHue: hue, saturation: 0.75, brightness: 0.8, alpha: 1).cgColor)
        context.fill(CGRect(
            x: (y * 7) % max(1, width / 3),
            y: y,
            width: max(20, width * 2 / 3),
            height: 5 + (y / 12) % 5
        ))
    }
    return try #require(context.makeImage())
}

private func makeScrollingViewport(
    source: CGImage,
    offset: Int,
    height: Int,
    frozenHeaderHeight: Int
) throws -> CGImage {
    let content = try #require(source.cropping(to: CGRect(
        x: 0,
        y: offset,
        width: source.width,
        height: height
    )))
    let context = try #require(CGContext(
        data: nil,
        width: source.width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))

    context.draw(content, in: CGRect(x: 0, y: 0, width: source.width, height: height))
    context.setFillColor(NSColor.black.cgColor)
    context.fill(CGRect(
        x: 0,
        y: height - frozenHeaderHeight,
        width: source.width,
        height: frozenHeaderHeight
    ))
    for x in stride(from: 0, to: source.width, by: 17) {
        context.setFillColor(NSColor.systemYellow.cgColor)
        context.fill(CGRect(
            x: x,
            y: height - frozenHeaderHeight + 5,
            width: 8,
            height: 9
        ))
    }
    return try #require(context.makeImage())
}

private func makeScrollingViewportWithFooter(
    source: CGImage,
    offset: Int,
    height: Int,
    frozenFooterHeight: Int
) throws -> CGImage {
    let content = try #require(source.cropping(to: CGRect(
        x: 0,
        y: offset,
        width: source.width,
        height: height
    )))
    let context = try #require(CGContext(
        data: nil,
        width: source.width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.draw(content, in: CGRect(x: 0, y: 0, width: source.width, height: height))
    // CGContext origin is bottom-left, so y=0 is the bottom of the image.
    context.setFillColor(NSColor.darkGray.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: source.width, height: frozenFooterHeight))
    return try #require(context.makeImage())
}

private func makeInvertedPatternImage(width: Int, height: Int) throws -> CGImage {
    let context = try #require(CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.setFillColor(NSColor.black.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    for y in stride(from: 0, to: height, by: 16) {
        context.setFillColor(NSColor.systemYellow.cgColor)
        context.fill(CGRect(x: 12, y: y, width: width - 24, height: 4))
    }
    return try #require(context.makeImage())
}

private func makeViewportWithLeftSidebar(
    source: CGImage,
    offset: Int,
    height: Int,
    sidebarWidth: Int,
    structured: Bool
) throws -> CGImage {
    let totalWidth = sidebarWidth + source.width
    let content = try #require(source.cropping(to: CGRect(
        x: 0,
        y: offset,
        width: source.width,
        height: height
    )))
    let context = try #require(CGContext(
        data: nil,
        width: totalWidth,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.setFillColor(NSColor.white.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: totalWidth, height: height))
    context.draw(content, in: CGRect(x: sidebarWidth, y: 0, width: source.width, height: height))

    if structured {
        context.setFillColor(NSColor(calibratedWhite: 0.14, alpha: 1).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: sidebarWidth, height: height))
        for y in stride(from: 10, to: height - 10, by: 18) {
            context.setFillColor(NSColor(calibratedWhite: 0.78, alpha: 1).cgColor)
            context.fill(CGRect(x: 12, y: y, width: sidebarWidth - 24, height: 6))
        }
        context.setFillColor(NSColor(calibratedWhite: 0.35, alpha: 1).cgColor)
        context.fill(CGRect(x: sidebarWidth - 1, y: 0, width: 1, height: height))
    }
    return try #require(context.makeImage())
}
