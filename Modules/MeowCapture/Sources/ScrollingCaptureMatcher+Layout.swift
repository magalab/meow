@preconcurrency import CoreGraphics
import Foundation

public struct ScrollingCaptureHorizontalMargins: Equatable, Sendable {
    public let matchLeft: Int
    public let matchRight: Int
    public let cropLeft: Int
    public let cropRight: Int

    public init(
        matchLeft: Int,
        matchRight: Int,
        cropLeft: Int,
        cropRight: Int
    ) {
        self.matchLeft = matchLeft
        self.matchRight = matchRight
        self.cropLeft = cropLeft
        self.cropRight = cropRight
    }

    public static let zero = ScrollingCaptureHorizontalMargins(
        matchLeft: 0,
        matchRight: 0,
        cropLeft: 0,
        cropRight: 0
    )
}

extension ScrollingCaptureMatcher {
    struct RowSignature {
        let meanLuminance: Double
        let meanGradient: Double
    }

    struct PixelBuffer {
        let width: Int
        let height: Int
        let bytes: [UInt8]

        init?(_ image: CGImage) {
            let width = image.width
            let height = image.height
            guard width > 0, height > 0 else { return nil }

            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            let rendered = bytes.withUnsafeMutableBytes { storage -> Bool in
                guard let baseAddress = storage.baseAddress,
                      let context = CGContext(
                          data: baseAddress,
                          width: width,
                          height: height,
                          bitsPerComponent: 8,
                          bytesPerRow: width * 4,
                          space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                      )
                else { return false }
                context.interpolationQuality = .none
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            guard rendered else { return nil }
            self.width = width
            self.height = height
            self.bytes = bytes
        }

        func difference(at firstIndex: Int, versus other: PixelBuffer, at secondIndex: Int) -> Int {
            abs(Int(bytes[firstIndex]) - Int(other.bytes[secondIndex]))
                + abs(Int(bytes[firstIndex + 1]) - Int(other.bytes[secondIndex + 1]))
                + abs(Int(bytes[firstIndex + 2]) - Int(other.bytes[secondIndex + 2]))
        }

        func luminance(x: Int, y: Int) -> Int {
            let index = (y * width + x) * 4
            return (Int(bytes[index]) * 54
                + Int(bytes[index + 1]) * 183
                + Int(bytes[index + 2]) * 19) >> 8
        }

        func rowSignatures(cropLeft: Int, usableWidth: Int) -> [RowSignature] {
            let startX = max(2, cropLeft + 2)
            let endX = min(width - 2, cropLeft + usableWidth - 2)
            let span = max(1, endX - startX)
            let xStep = max(2, span / 96)
            var result: [RowSignature] = []
            result.reserveCapacity(height)
            for y in 0..<height {
                var lumSum = 0
                var gradSum = 0
                var samples = 0
                var previousLum: Int?
                for x in stride(from: startX, to: max(startX + 1, endX), by: xStep) {
                    let lum = luminance(x: x, y: y)
                    lumSum += lum
                    if let prev = previousLum {
                        gradSum += abs(lum - prev)
                    }
                    previousLum = lum
                    samples += 1
                }
                let denom = max(1, samples)
                result.append(RowSignature(
                    meanLuminance: Double(lumSum) / Double(denom),
                    meanGradient: Double(gradSum) / Double(max(1, denom - 1))
                ))
            }
            return result
        }
    }

    public static func staticHorizontalMargins(
        previous: CGImage,
        current: CGImage,
        frozenHeaderHeight: Int = 0,
        frozenFooterHeight: Int = 0
    ) -> ScrollingCaptureHorizontalMargins {
        guard previous.width == current.width,
              previous.height == current.height,
              previous.width >= 40,
              previous.height >= 40,
              let previousPixels = PixelBuffer(previous),
              let currentPixels = PixelBuffer(current)
        else { return .zero }

        let cropTop = min(max(0, frozenHeaderHeight), previous.height / 3)
        let cropBottom = min(max(0, frozenFooterHeight), previous.height / 3)
        return detectHorizontalMargins(
            previousPixels,
            currentPixels,
            cropTop: cropTop,
            cropBottom: cropBottom
        )
    }

    public static func frozenHeaderHeight(
        previous: CGImage,
        current: CGImage,
        leftMargin: Int = 0,
        rightMargin: Int = 0
    ) -> Int {
        guard previous.width == current.width,
              previous.height == current.height,
              previous.width >= 40,
              previous.height >= 40,
              let previousPixels = PixelBuffer(previous),
              let currentPixels = PixelBuffer(current)
        else { return 0 }

        let startX = max(4, min(leftMargin + 4, previous.width - 24))
        let endX = max(startX + 1, previous.width - max(20, rightMargin + 4))
        let maximumHeight = previous.height * 2 / 5
        let xStep = max(2, (endX - startX) / 160)
        var stableRows = 0
        for y in 0..<maximumHeight {
            var rowDifference = 0
            var samples = 0
            for x in stride(from: startX, to: endX, by: xStep) {
                let index = (y * previous.width + x) * 4
                rowDifference += previousPixels.difference(
                    at: index,
                    versus: currentPixels,
                    at: index
                )
                samples += 1
            }
            let normalized = samples > 0
                ? Double(rowDifference) / Double(samples * 3 * 255)
                : 1
            if normalized > 0.025 {
                break
            }
            stableRows += 1
        }
        return stableRows >= 10 ? stableRows : 0
    }

    public static func frozenFooterHeight(
        previous: CGImage,
        current: CGImage,
        leftMargin: Int = 0,
        rightMargin: Int = 0
    ) -> Int {
        guard previous.width == current.width,
              previous.height == current.height,
              previous.width >= 40,
              previous.height >= 40,
              let previousPixels = PixelBuffer(previous),
              let currentPixels = PixelBuffer(current)
        else { return 0 }

        let startX = max(4, min(leftMargin + 4, previous.width - 24))
        let endX = max(startX + 1, previous.width - max(20, rightMargin + 4))
        let maximumHeight = previous.height * 2 / 5
        let xStep = max(2, (endX - startX) / 160)
        var stableRows = 0
        for distance in 0..<maximumHeight {
            let y = previous.height - 1 - distance
            var rowDifference = 0
            var samples = 0
            for x in stride(from: startX, to: endX, by: xStep) {
                let index = (y * previous.width + x) * 4
                rowDifference += previousPixels.difference(
                    at: index,
                    versus: currentPixels,
                    at: index
                )
                samples += 1
            }
            let normalized = samples > 0
                ? Double(rowDifference) / Double(samples * 3 * 255)
                : 1
            if normalized > 0.025 {
                break
            }
            stableRows += 1
        }
        return stableRows >= 10 ? stableRows : 0
    }

    static func detectHorizontalMargins(
        _ previous: PixelBuffer,
        _ current: PixelBuffer,
        cropTop: Int,
        cropBottom: Int
    ) -> ScrollingCaptureHorizontalMargins {
        let width = previous.width
        let scrollableHeight = previous.height - cropTop - cropBottom
        guard width >= 40, scrollableHeight >= 32 else { return .zero }

        let yStart = cropTop + max(4, scrollableHeight / 10)
        let yEnd = previous.height - cropBottom - max(4, scrollableHeight / 10)
        guard yEnd > yStart + 8 else { return .zero }
        let yStep = max(2, (yEnd - yStart) / 64)

        let maxScan = width * 55 / 100
        let staticLeft = scanStaticColumnsFromLeft(
            previous,
            current,
            maxScan: maxScan,
            yStart: yStart,
            yEnd: yEnd,
            yStep: yStep
        )
        let staticRight = scanStaticColumnsFromRight(
            previous,
            current,
            maxScan: maxScan,
            yStart: yStart,
            yEnd: yEnd,
            yStep: yStep
        )

        let minimumScrollableWidth = max(48, width * 35 / 100)
        let effectiveStaticLeft: Int
        let effectiveStaticRight: Int
        if width - staticLeft - staticRight >= minimumScrollableWidth {
            effectiveStaticLeft = staticLeft
            effectiveStaticRight = staticRight
        } else {
            effectiveStaticLeft = 0
            effectiveStaticRight = 0
        }

        let minimumSidebarWidth = max(24, Int(Double(width) * 0.08))
        var cropLeft = 0
        if effectiveStaticLeft >= minimumSidebarWidth,
           hasRegionVisualStructure(
               previous,
               xRange: 0..<effectiveStaticLeft,
               yStart: yStart,
               yEnd: yEnd,
               yStep: yStep
           )
        {
            let lastContentX = lastStructuredColumn(
                previous,
                in: 0..<effectiveStaticLeft,
                yStart: yStart,
                yEnd: yEnd,
                yStep: yStep
            )
            cropLeft = min(effectiveStaticLeft, max(lastContentX + 2, effectiveStaticLeft - 10))
        }

        var cropRight = 0
        if effectiveStaticRight >= minimumSidebarWidth,
           hasRegionVisualStructure(
               previous,
               xRange: (width - effectiveStaticRight)..<width,
               yStart: yStart,
               yEnd: yEnd,
               yStep: yStep
           )
        {
            let firstContentX = firstStructuredColumn(
                previous,
                in: (width - effectiveStaticRight)..<width,
                yStart: yStart,
                yEnd: yEnd,
                yStep: yStep
            )
            let fromRight = width - firstContentX
            cropRight = min(effectiveStaticRight, max(fromRight + 2, effectiveStaticRight - 10))
        }

        let narrowRight = detectRightMargin(previous, current)
        var matchLeft = effectiveStaticLeft >= 8 ? effectiveStaticLeft : 0
        var matchRight = max(narrowRight, effectiveStaticRight >= 8 ? effectiveStaticRight : 0)
        if width - matchLeft - matchRight < 32 {
            matchLeft = 0
            matchRight = narrowRight
            cropLeft = 0
            cropRight = 0
        }

        return ScrollingCaptureHorizontalMargins(
            matchLeft: matchLeft,
            matchRight: matchRight,
            cropLeft: cropLeft,
            cropRight: cropRight
        )
    }

    static func detectRightMargin(_ previous: PixelBuffer, _ current: PixelBuffer) -> Int {
        let maximumWidth = min(24, previous.width / 10)
        guard maximumWidth >= 3 else { return 0 }
        let yStart = previous.height / 5
        let yEnd = previous.height * 4 / 5
        let yStep = max(2, (yEnd - yStart) / 48)
        var stableColumns = 0

        for distance in 0..<maximumWidth {
            let x = previous.width - 1 - distance
            var totalDifference = 0
            var samples = 0
            for y in stride(from: yStart, to: yEnd, by: yStep) {
                let index = (y * previous.width + x) * 4
                totalDifference += previous.difference(at: index, versus: current, at: index)
                samples += 1
            }
            let normalized = samples > 0
                ? Double(totalDifference) / Double(samples * 3 * 255)
                : 1
            if normalized < 0.035 {
                stableColumns += 1
            } else if stableColumns >= 3 {
                break
            } else {
                stableColumns = 0
            }
        }
        return stableColumns >= 3 ? min(maximumWidth, stableColumns + 4) : 0
    }

    static func hasEnoughVisualDetail(
        _ pixels: PixelBuffer,
        cropTop: Int,
        cropBottom: Int,
        cropLeft: Int,
        cropWidth: Int
    ) -> Bool {
        let endY = pixels.height - cropBottom
        let endX = min(pixels.width, cropLeft + cropWidth)
        guard endY > cropTop, endX > cropLeft else { return false }
        let xStep = max(2, cropWidth / 64)
        let yStep = max(2, (endY - cropTop) / 48)
        var sum = 0.0
        var sumOfSquares = 0.0
        var count = 0.0
        for y in stride(from: cropTop, to: endY, by: yStep) {
            for x in stride(from: cropLeft, to: endX, by: xStep) {
                let value = Double(pixels.luminance(x: x, y: y))
                sum += value
                sumOfSquares += value * value
                count += 1
            }
        }
        guard count > 0 else { return false }
        let variance = sumOfSquares / count - pow(sum / count, 2)
        return variance > 16
    }

    // MARK: - Column Scan Helpers

    private static func columnMeanDifference(
        _ previous: PixelBuffer,
        _ current: PixelBuffer,
        x: Int,
        yStart: Int,
        yEnd: Int,
        yStep: Int
    ) -> Double {
        var totalDifference = 0
        var samples = 0
        for y in stride(from: yStart, to: yEnd, by: yStep) {
            let index = (y * previous.width + x) * 4
            totalDifference += previous.difference(at: index, versus: current, at: index)
            samples += 1
        }
        guard samples > 0 else { return 1 }
        return Double(totalDifference) / Double(samples * 3 * 255)
    }

    private static func scanStaticColumnsFromLeft(
        _ previous: PixelBuffer,
        _ current: PixelBuffer,
        maxScan: Int,
        yStart: Int,
        yEnd: Int,
        yStep: Int
    ) -> Int {
        var consecutiveChanging = 0
        var lastStatic = -1
        for x in 0..<maxScan {
            let diff = columnMeanDifference(
                previous,
                current,
                x: x,
                yStart: yStart,
                yEnd: yEnd,
                yStep: yStep
            )
            if diff < 0.018 {
                consecutiveChanging = 0
                lastStatic = x
            } else {
                consecutiveChanging += 1
                if consecutiveChanging >= 2 {
                    break
                }
            }
        }
        return lastStatic + 1
    }

    private static func scanStaticColumnsFromRight(
        _ previous: PixelBuffer,
        _ current: PixelBuffer,
        maxScan: Int,
        yStart: Int,
        yEnd: Int,
        yStep: Int
    ) -> Int {
        var consecutiveChanging = 0
        var lastStaticDistance = -1
        for distance in 0..<maxScan {
            let x = previous.width - 1 - distance
            let diff = columnMeanDifference(
                previous,
                current,
                x: x,
                yStart: yStart,
                yEnd: yEnd,
                yStep: yStep
            )
            if diff < 0.018 {
                consecutiveChanging = 0
                lastStaticDistance = distance
            } else {
                consecutiveChanging += 1
                if consecutiveChanging >= 2 {
                    break
                }
            }
        }
        return lastStaticDistance + 1
    }

    private static func hasRegionVisualStructure(
        _ pixels: PixelBuffer,
        xRange: Range<Int>,
        yStart: Int,
        yEnd: Int,
        yStep: Int
    ) -> Bool {
        guard xRange.count >= 8 else { return false }
        let xStep = max(2, xRange.count / 32)
        var sum = 0.0
        var sumOfSquares = 0.0
        var count = 0.0
        for y in stride(from: yStart, to: yEnd, by: yStep) {
            for x in stride(from: xRange.lowerBound, to: xRange.upperBound, by: xStep) {
                let value = Double(pixels.luminance(x: x, y: y))
                sum += value
                sumOfSquares += value * value
                count += 1
            }
        }
        guard count > 0 else { return false }
        let variance = sumOfSquares / count - pow(sum / count, 2)
        return variance > 30
    }

    private static func columnHasStructure(
        _ pixels: PixelBuffer,
        x: Int,
        neighborX: Int,
        yStart: Int,
        yEnd: Int,
        yStep: Int
    ) -> Bool {
        var sum = 0.0
        var sumOfSquares = 0.0
        var edgeSum = 0.0
        var count = 0.0
        for y in stride(from: yStart, to: yEnd, by: yStep) {
            let lum = Double(pixels.luminance(x: x, y: y))
            let neighborLum = Double(pixels.luminance(x: neighborX, y: y))
            sum += lum
            sumOfSquares += lum * lum
            edgeSum += abs(lum - neighborLum)
            count += 1
        }
        guard count > 0 else { return false }
        let variance = sumOfSquares / count - pow(sum / count, 2)
        let meanEdge = edgeSum / count
        return variance > 20 || meanEdge > 4
    }

    private static func lastStructuredColumn(
        _ pixels: PixelBuffer,
        in xRange: Range<Int>,
        yStart: Int,
        yEnd: Int,
        yStep: Int
    ) -> Int {
        for x in stride(from: xRange.upperBound - 1, through: xRange.lowerBound, by: -1) {
            let neighborX = min(pixels.width - 1, x + 1)
            if columnHasStructure(
                pixels,
                x: x,
                neighborX: neighborX,
                yStart: yStart,
                yEnd: yEnd,
                yStep: yStep
            ) {
                return x
            }
        }
        return xRange.lowerBound
    }

    private static func firstStructuredColumn(
        _ pixels: PixelBuffer,
        in xRange: Range<Int>,
        yStart: Int,
        yEnd: Int,
        yStep: Int
    ) -> Int {
        for x in xRange {
            let neighborX = max(0, x - 1)
            if columnHasStructure(
                pixels,
                x: x,
                neighborX: neighborX,
                yStart: yStart,
                yEnd: yEnd,
                yStep: yStep
            ) {
                return x
            }
        }
        return max(xRange.lowerBound, xRange.upperBound - 1)
    }
}
