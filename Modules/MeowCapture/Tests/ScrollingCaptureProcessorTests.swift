import AppKit
import CoreGraphics
import MeowCapture
import Testing

struct ScrollingCaptureProcessorTests {
    @Test("Scrolling capture processor preserves every row at a matched seam")
    func preservesRowsAtMatchedSeam() async throws {
        let source = try makeScrollingSourceImage(width: 220, height: 360)
        let viewportHeight = 180
        let offset = 48
        let previous = try #require(source.cropping(to: CGRect(
            x: 0,
            y: 0,
            width: source.width,
            height: viewportHeight
        )))
        let current = try #require(source.cropping(to: CGRect(
            x: 0,
            y: offset,
            width: source.width,
            height: viewportHeight
        )))
        let expected = try #require(source.cropping(to: CGRect(
            x: 0,
            y: 0,
            width: source.width,
            height: viewportHeight + offset
        )))
        let processor = ScrollingCaptureProcessor(
            firstFrame: previous,
            configuration: makeDefaultProcessorConfiguration()
        )

        let outcome = await processor.process(current, isAutoScrolling: false)
        guard case .appended = outcome else {
            Issue.record("Expected the known-offset frame to be appended")
            return
        }
        let finalImage = try #require(await processor.makeFinalImage())
        #expect(!finalImage.isReduced)
        #expect(finalImage.image.height == viewportHeight + offset)
        #expect(normalizedImageBytes(finalImage.image) == normalizedImageBytes(expected))
    }

    @Test("Automatic scrolling completes after repeated stable frames")
    func completesAfterRepeatedStableFrames() async throws {
        let frame = try makeScrollingSourceImage(width: 160, height: 120)
        let processor = ScrollingCaptureProcessor(
            firstFrame: frame,
            configuration: makeDefaultProcessorConfiguration()
        )

        _ = await processor.process(frame, isAutoScrolling: true)
        _ = await processor.process(frame, isAutoScrolling: true)
        let result = await processor.process(frame, isAutoScrolling: true)
        guard case let .reachedLimit(reason, _) = result else {
            Issue.record("Expected stable automatic capture to finish")
            return
        }
        #expect(reason == .completed)
    }

    @Test("Scrolling capture proactively reduces an oversized final image")
    func reducesOversizedFinalImage() async throws {
        let frame = try makeScrollingSourceImage(width: 100, height: 100)
        let processor = ScrollingCaptureProcessor(
            firstFrame: frame,
            configuration: makeDefaultProcessorConfiguration()
        )

        let finalImage = try #require(await processor.makeFinalImage(maximumPixels: 5_000))
        #expect(finalImage.isReduced)
        #expect(finalImage.image.width * finalImage.image.height <= 5_100)
    }

    @Test("Scrolling capture processor keeps a sticky bottom footer only once at the bottom")
    func keepsStickyFooterOnlyOnce() async throws {
        let source = try makeScrollingSourceImage(width: 220, height: 360)
        let viewportHeight = 180
        let footerHeight = 24
        let offset = 48

        func makeFrame(at offset: Int) throws -> CGImage {
            let crop = try #require(source.cropping(to: CGRect(x: 0, y: offset, width: 220, height: viewportHeight)))
            let ctx = try #require(CGContext(
                data: nil,
                width: 220,
                height: viewportHeight,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            ctx.draw(crop, in: CGRect(x: 0, y: 0, width: 220, height: viewportHeight))
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 220, height: footerHeight))
            return try #require(ctx.makeImage())
        }

        let first = try makeFrame(at: 0)
        let second = try makeFrame(at: offset)
        let processor = ScrollingCaptureProcessor(
            firstFrame: first,
            configuration: makeDefaultProcessorConfiguration()
        )
        let outcome = await processor.process(second, isAutoScrolling: false)
        guard case .appended = outcome else {
            Issue.record("Expected frame with sticky footer to append cleanly")
            return
        }
        let finalImage = try #require(await processor.makeFinalImage())
        #expect(finalImage.image.height == viewportHeight + offset)
    }

    @Test("Processor automatically crops confirmed structured left sidebar without repeating it")
    func cropsConfirmedStaticLeftSidebar() async throws {
        let contentWidth = 240
        let sidebarWidth = 72
        let viewportHeight = 200
        let step = 52
        let source = try makeScrollingSourceImage(width: contentWidth, height: 420)

        func makeFrame(at yOffset: Int) throws -> CGImage {
            let content = try #require(source.cropping(to: CGRect(
                x: 0,
                y: yOffset,
                width: contentWidth,
                height: viewportHeight
            )))
            let totalWidth = sidebarWidth + contentWidth
            let context = try #require(CGContext(
                data: nil,
                width: totalWidth,
                height: viewportHeight,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.setFillColor(NSColor.white.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: totalWidth, height: viewportHeight))
            context.draw(content, in: CGRect(x: sidebarWidth, y: 0, width: contentWidth, height: viewportHeight))
            context.setFillColor(NSColor(calibratedWhite: 0.14, alpha: 1).cgColor)
            context.fill(CGRect(x: 0, y: 0, width: sidebarWidth, height: viewportHeight))
            for y in stride(from: 10, to: viewportHeight - 10, by: 18) {
                context.setFillColor(NSColor(calibratedWhite: 0.78, alpha: 1).cgColor)
                context.fill(CGRect(x: 12, y: y, width: sidebarWidth - 24, height: 6))
            }
            context.setFillColor(NSColor(calibratedWhite: 0.35, alpha: 1).cgColor)
            context.fill(CGRect(x: sidebarWidth - 1, y: 0, width: 1, height: viewportHeight))
            return try #require(context.makeImage())
        }

        let first = try makeFrame(at: 0)
        let second = try makeFrame(at: step)
        let third = try makeFrame(at: step * 2)
        let processor = ScrollingCaptureProcessor(
            firstFrame: first,
            configuration: makeDefaultProcessorConfiguration()
        )
        guard case .appended = await processor.process(second, isAutoScrolling: false),
              case .appended = await processor.process(third, isAutoScrolling: false)
        else {
            Issue.record("Expected both scrolled frames with static sidebar to append cleanly")
            return
        }

        let finalImage = try #require(await processor.makeFinalImage())
        #expect(finalImage.image.height == viewportHeight + step * 2)
        #expect(finalImage.image.width <= contentWidth + 4)
        #expect(finalImage.image.width >= contentWidth - 4)
    }
}

private func makeDefaultProcessorConfiguration() -> ScrollingCaptureProcessorConfiguration {
    ScrollingCaptureProcessorConfiguration(
        maximumHeightPixels: 30_000,
        maximumTotalPixels: 80_000_000,
        automaticallyDetectFrozenHeader: true
    )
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

private func normalizedImageBytes(_ image: CGImage) -> Data {
    var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
    bytes.withUnsafeMutableBytes { storage in
        let context = CGContext(
            data: storage.baseAddress,
            width: image.width,
            height: image.height,
            bitsPerComponent: 8,
            bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    }
    return Data(bytes)
}
