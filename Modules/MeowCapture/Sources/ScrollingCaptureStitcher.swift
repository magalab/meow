import CoreGraphics
import Foundation

public enum ScrollingCaptureAppendResult: Equatable {
    case appended
    case maximumHeight
    case maximumPixels
    case invalidFrame
}

public final class ScrollingCaptureStitcher {
    private let maximumHeight: Int
    private let maximumPixels: Int
    private let batchSize: Int
    private(set) var width: Int
    private var cropLeft: Int = 0
    private var cropRight: Int = 0
    private var scrollableHeight: Int
    private var activeFooterHeight: Int = 0
    private var frozenFooterImage: CGImage?
    private var chunks: [CGImage]
    private var pendingStrips: [CGImage] = []

    public init(
        firstFrame: CGImage,
        maximumHeight: Int,
        maximumPixels: Int,
        batchSize: Int = 12
    ) {
        self.maximumHeight = maximumHeight
        self.maximumPixels = maximumPixels
        self.batchSize = max(2, batchSize)
        width = firstFrame.width
        scrollableHeight = firstFrame.height
        chunks = [firstFrame]
    }

    public var outputWidth: Int {
        max(1, width - cropLeft - cropRight)
    }

    public var totalHeight: Int {
        scrollableHeight + (frozenFooterImage?.height ?? 0)
    }

    public var pixelSize: CGSize {
        CGSize(width: outputWidth, height: totalHeight)
    }

    public func setHorizontalCrop(left: Int, right: Int) {
        let clampedLeft = max(0, min(left, width - 32))
        let clampedRight = max(0, min(right, width - clampedLeft - 32))
        cropLeft = clampedLeft
        cropRight = clampedRight
    }

    var stripCount: Int {
        chunks.count + pendingStrips.count + (frozenFooterImage == nil ? 0 : 1)
    }

    public func appendBottomRows(from frame: CGImage, count: Int) -> ScrollingCaptureAppendResult {
        guard frame.width == width, count > 0, count <= frame.height else {
            return .invalidFrame
        }
        let proposedHeight = totalHeight + count
        if maximumHeight > 0, proposedHeight > maximumHeight {
            return .maximumHeight
        }
        if maximumPixels > 0,
           Int64(width) * Int64(proposedHeight) > Int64(maximumPixels)
        {
            return .maximumPixels
        }
        let cropRect = CGRect(x: 0, y: frame.height - count, width: frame.width, height: count)
        guard let strip = frame.cropping(to: cropRect) else { return .invalidFrame }
        pendingStrips.append(strip)
        scrollableHeight += count
        if pendingStrips.count >= batchSize {
            flushPendingStrips()
        }
        return .appended
    }

    /// Appends a matched scrolling frame by cutting at `seamYInCurrent` (the cleanest row
    /// inside the overlap region) and keeping any sticky `frozenFooterHeight` separate so it
    /// appears only once at the very bottom of the final stitched image.
    public func appendFrame(
        _ frame: CGImage,
        offset: Int,
        seamYInCurrent: Int,
        frozenFooterHeight: Int = 0
    ) -> ScrollingCaptureAppendResult {
        guard frame.width == width, offset > 0, offset < frame.height else {
            return .invalidFrame
        }

        let targetFooter = min(max(0, frozenFooterHeight), frame.height / 3)
        let effectiveFooter = max(activeFooterHeight, targetFooter)
        let scrollableBottom = frame.height - effectiveFooter
        guard scrollableBottom > offset else {
            return .invalidFrame
        }

        let clampedSeamY = min(max(0, seamYInCurrent), scrollableBottom - offset)
        let trimForSeam = max(0, scrollableBottom - (clampedSeamY + offset))
        let stripHeight = scrollableBottom - clampedSeamY
        guard stripHeight > 0 else { return .invalidFrame }

        let proposedTotalHeight = totalHeight + offset
        if maximumHeight > 0, proposedTotalHeight > maximumHeight {
            return .maximumHeight
        }
        if maximumPixels > 0,
           Int64(width) * Int64(proposedTotalHeight) > Int64(maximumPixels)
        {
            return .maximumPixels
        }

        let cropRect = CGRect(x: 0, y: clampedSeamY, width: frame.width, height: stripHeight)
        guard let strip = frame.cropping(to: cropRect) else { return .invalidFrame }

        let nextFooterImage: CGImage?
        if effectiveFooter > 0 {
            let footerRect = CGRect(x: 0, y: scrollableBottom, width: frame.width, height: effectiveFooter)
            guard let footerCrop = frame.cropping(to: footerRect) else { return .invalidFrame }
            nextFooterImage = footerCrop
        } else {
            nextFooterImage = nil
        }

        // If a sticky footer was just discovered, remove those footer rows from the
        // accumulated scrollable body so the footer is not duplicated.
        let additionalFooterTrim = effectiveFooter - activeFooterHeight
        let totalTrim = additionalFooterTrim + trimForSeam
        if totalTrim > 0 {
            guard trimScrollableBottomRows(count: totalTrim) else {
                return .invalidFrame
            }
        }

        activeFooterHeight = effectiveFooter
        frozenFooterImage = nextFooterImage
        pendingStrips.append(strip)
        scrollableHeight += stripHeight
        if pendingStrips.count >= batchSize {
            flushPendingStrips()
        }
        return .appended
    }

    public func makeImage() -> CGImage? {
        flushPendingStrips()
        return Self.composeVertically(
            allComposedImages(),
            cropLeft: cropLeft,
            cropWidth: outputWidth,
            outputWidth: outputWidth,
            outputHeight: totalHeight
        )
    }

    public func makeReducedImage(maximumPixels: Int = 20_000_000) -> CGImage? {
        flushPendingStrips()
        let croppedWidth = outputWidth
        guard maximumPixels > 0, totalHeight > 0, croppedWidth > 0 else { return nil }
        let currentPixels = Double(croppedWidth) * Double(totalHeight)
        let scale = min(1, sqrt(Double(maximumPixels) / currentPixels))
        guard scale.isFinite, scale > 0 else { return nil }
        let scaledWidth = max(1, Int((Double(croppedWidth) * scale).rounded()))
        let scaledHeight = max(1, Int((Double(totalHeight) * scale).rounded()))
        return Self.composeVertically(
            allComposedImages(),
            cropLeft: cropLeft,
            cropWidth: croppedWidth,
            outputWidth: scaledWidth,
            outputHeight: scaledHeight
        )
    }

    public func makePreview(maximumSize: CGSize = CGSize(width: 260, height: 420)) -> CGImage? {
        var allChunks = chunks + pendingStrips
        if let frozenFooterImage {
            allChunks.append(frozenFooterImage)
        }
        let croppedWidth = outputWidth
        guard !allChunks.isEmpty, totalHeight > 0, croppedWidth > 0 else { return nil }
        let scale = min(
            maximumSize.width / CGFloat(croppedWidth),
            maximumSize.height / CGFloat(totalHeight),
            1
        )
        let previewWidth = max(1, Int((CGFloat(croppedWidth) * scale).rounded()))
        let previewHeight = max(1, Int((CGFloat(totalHeight) * scale).rounded()))
        guard let context = CGContext(
            data: nil,
            width: previewWidth,
            height: previewHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        context.interpolationQuality = .medium
        let shouldCrop = cropLeft > 0 || croppedWidth < width
        var consumedHeight = 0
        for chunk in allChunks {
            let scaledHeight = CGFloat(chunk.height) * scale
            let y = CGFloat(previewHeight) - CGFloat(consumedHeight) * scale - scaledHeight
            let drawable: CGImage
            if shouldCrop,
               let cropped = chunk.cropping(
                   to: CGRect(x: cropLeft, y: 0, width: croppedWidth, height: chunk.height)
               )
            {
                drawable = cropped
            } else {
                drawable = chunk
            }
            context.draw(
                drawable,
                in: CGRect(x: 0, y: y, width: CGFloat(previewWidth), height: scaledHeight)
            )
            consumedHeight += chunk.height
        }
        return context.makeImage()
    }

    private func allComposedImages() -> [CGImage] {
        if let frozenFooterImage {
            return chunks + [frozenFooterImage]
        }
        return chunks
    }

    private func trimScrollableBottomRows(count: Int) -> Bool {
        guard count > 0, count < scrollableHeight else { return false }
        var remaining = count

        while remaining > 0, let last = pendingStrips.popLast() {
            if last.height <= remaining {
                remaining -= last.height
                scrollableHeight -= last.height
            } else {
                let keepHeight = last.height - remaining
                guard let trimmed = last.cropping(
                    to: CGRect(x: 0, y: 0, width: last.width, height: keepHeight)
                ) else { return false }
                pendingStrips.append(trimmed)
                scrollableHeight -= remaining
                remaining = 0
            }
        }

        while remaining > 0, let last = chunks.popLast() {
            if last.height <= remaining {
                remaining -= last.height
                scrollableHeight -= last.height
            } else {
                let keepHeight = last.height - remaining
                guard let trimmed = last.cropping(
                    to: CGRect(x: 0, y: 0, width: last.width, height: keepHeight)
                ) else { return false }
                chunks.append(trimmed)
                scrollableHeight -= remaining
                remaining = 0
            }
        }

        return remaining == 0
    }

    private func flushPendingStrips() {
        guard !pendingStrips.isEmpty else { return }
        if let combined = Self.composeVertically(pendingStrips) {
            chunks.append(combined)
        } else {
            chunks.append(contentsOf: pendingStrips)
        }
        pendingStrips.removeAll(keepingCapacity: true)
    }

    private static func composeVertically(_ images: [CGImage]) -> CGImage? {
        guard let first = images.first else { return nil }
        let width = first.width
        guard images.allSatisfy({ $0.width == width }) else { return nil }
        let height = images.reduce(0) { $0 + $1.height }
        return composeVertically(
            images,
            cropLeft: 0,
            cropWidth: width,
            outputWidth: width,
            outputHeight: height
        )
    }

    private static func composeVertically(
        _ images: [CGImage],
        cropLeft: Int,
        cropWidth: Int,
        outputWidth: Int,
        outputHeight: Int
    ) -> CGImage? {
        guard let first = images.first else { return nil }
        let sourceWidth = first.width
        guard images.allSatisfy({ $0.width == sourceWidth }) else { return nil }
        let sourceHeight = images.reduce(0) { $0 + $1.height }
        guard sourceHeight > 0, outputWidth > 0, outputHeight > 0 else { return nil }
        guard let context = CGContext(
                  data: nil,
                  width: outputWidth,
                  height: outputHeight,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: first.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }

        let shouldCrop = cropLeft > 0 || cropWidth < sourceWidth
        var consumedHeight = 0
        for image in images {
            let scaledStart = Int(
                (Double(consumedHeight) * Double(outputHeight) / Double(sourceHeight)).rounded()
            )
            let scaledEnd = Int(
                (Double(consumedHeight + image.height) * Double(outputHeight) / Double(sourceHeight)).rounded()
            )
            let scaledHeight = scaledEnd - scaledStart
            let y = outputHeight - scaledEnd
            if scaledHeight > 0 {
                let drawable: CGImage
                if shouldCrop,
                   let cropped = image.cropping(
                       to: CGRect(x: cropLeft, y: 0, width: cropWidth, height: image.height)
                   )
                {
                    drawable = cropped
                } else {
                    drawable = image
                }
                context.draw(
                    drawable,
                    in: CGRect(x: 0, y: y, width: outputWidth, height: scaledHeight)
                )
            }
            consumedHeight += image.height
        }
        return context.makeImage()
    }
}
