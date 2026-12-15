@preconcurrency import CoreGraphics
import Foundation
@preconcurrency import Vision

public struct ScrollingCaptureMatch: Equatable, Sendable {
    public let verticalOffset: Int
    public let confidence: Double
    public let leftMargin: Int
    public let rightMargin: Int
    public let seamYInCurrent: Int
    public let frozenFooterHeight: Int

    public init(
        verticalOffset: Int,
        confidence: Double,
        leftMargin: Int = 0,
        rightMargin: Int,
        seamYInCurrent: Int = 0,
        frozenFooterHeight: Int = 0
    ) {
        self.verticalOffset = verticalOffset
        self.confidence = confidence
        self.leftMargin = leftMargin
        self.rightMargin = rightMargin
        self.seamYInCurrent = seamYInCurrent
        self.frozenFooterHeight = frozenFooterHeight
    }
}

public enum ScrollingCaptureMatcher {
    private static let maximumAcceptedError = 0.085
    private static let maximumSeamBandError = 0.055

    public static func match(
        previous: CGImage,
        current: CGImage,
        frozenHeaderHeight: Int = 0,
        frozenFooterHeight: Int = 0,
        horizontalMargins: ScrollingCaptureHorizontalMargins? = nil
    ) -> ScrollingCaptureMatch? {
        guard previous.width == current.width,
              previous.height == current.height,
              previous.width >= 40,
              previous.height >= 40,
              let previousPixels = PixelBuffer(previous),
              let currentPixels = PixelBuffer(current)
        else { return nil }

        let cropTop = min(max(0, frozenHeaderHeight), previous.height / 3)
        let cropBottom = min(max(0, frozenFooterHeight), previous.height / 3)
        let margins = horizontalMargins ?? detectHorizontalMargins(
            previousPixels,
            currentPixels,
            cropTop: cropTop,
            cropBottom: cropBottom
        )
        let cropLeft = margins.matchLeft
        let rightMargin = margins.matchRight
        let cropWidth = previous.width - cropLeft - rightMargin
        let cropHeight = previous.height - cropTop - cropBottom
        guard cropWidth >= 32, cropHeight >= 32,
              hasEnoughVisualDetail(
                  previousPixels,
                  cropTop: cropTop,
                  cropBottom: cropBottom,
                  cropLeft: cropLeft,
                  cropWidth: cropWidth
              )
        else { return nil }

        let maximumOffset = max(1, Int(Double(cropHeight) * 0.82))
        var candidates: [Int] = []

        // 1. Vision coarse translation estimate (fast on Retina frames)
        let previousForVision: CGImage
        let currentForVision: CGImage
        if cropTop > 0 || cropBottom > 0 || cropLeft > 0 || rightMargin > 0 {
            let cropRect = CGRect(x: cropLeft, y: cropTop, width: cropWidth, height: cropHeight)
            if let previousCrop = previous.cropping(to: cropRect),
               let currentCrop = current.cropping(to: cropRect)
            {
                previousForVision = previousCrop
                currentForVision = currentCrop
            } else {
                previousForVision = previous
                currentForVision = current
            }
        } else {
            previousForVision = previous
            currentForVision = current
        }

        let request = VNTranslationalImageRegistrationRequest(targetedCGImage: previousForVision)
        let handler = VNImageRequestHandler(cgImage: currentForVision)
        if (try? handler.perform([request])) != nil,
           let observation = request.results?.first as? VNImageTranslationAlignmentObservation
        {
            let coarseOffset = Int(abs(observation.alignmentTransform.ty).rounded())
            if coarseOffset >= 1, coarseOffset <= maximumOffset {
                candidates.append(coarseOffset)
            }
        }

        // 2. Full-range 1D row-signature scan (step = 1, never misses narrow text valleys)
        let projectionCandidates = topProjectionCandidates(
            previousPixels,
            currentPixels,
            maximumOffset: maximumOffset,
            cropTop: cropTop,
            cropBottom: cropBottom,
            cropLeft: cropLeft,
            rightMargin: rightMargin
        )
        for offset in projectionCandidates where !candidates.contains(offset) {
            candidates.append(offset)
        }

        return refineAndSelectBestMatch(
            previousPixels,
            currentPixels,
            seedOffsets: candidates,
            maximumOffset: maximumOffset,
            cropTop: cropTop,
            cropBottom: cropBottom,
            cropLeft: cropLeft,
            rightMargin: rightMargin
        )
    }

    static func matchUsingPixelFallback(
        previous: CGImage,
        current: CGImage,
        frozenHeaderHeight: Int = 0,
        frozenFooterHeight: Int = 0,
        horizontalMargins: ScrollingCaptureHorizontalMargins? = nil
    ) -> ScrollingCaptureMatch? {
        guard previous.width == current.width,
              previous.height == current.height,
              previous.width >= 40,
              previous.height >= 40,
              let previousPixels = PixelBuffer(previous),
              let currentPixels = PixelBuffer(current)
        else { return nil }

        let cropTop = min(max(0, frozenHeaderHeight), previous.height / 3)
        let cropBottom = min(max(0, frozenFooterHeight), previous.height / 3)
        let margins = horizontalMargins ?? detectHorizontalMargins(
            previousPixels,
            currentPixels,
            cropTop: cropTop,
            cropBottom: cropBottom
        )
        let cropLeft = margins.matchLeft
        let rightMargin = margins.matchRight
        let cropWidth = previous.width - cropLeft - rightMargin
        let cropHeight = previous.height - cropTop - cropBottom
        guard cropWidth >= 32,
              cropHeight >= 32,
              hasEnoughVisualDetail(
                  previousPixels,
                  cropTop: cropTop,
                  cropBottom: cropBottom,
                  cropLeft: cropLeft,
                  cropWidth: cropWidth
              )
        else { return nil }

        let maximumOffset = max(1, Int(Double(cropHeight) * 0.82))
        let seeds = topProjectionCandidates(
            previousPixels,
            currentPixels,
            maximumOffset: maximumOffset,
            cropTop: cropTop,
            cropBottom: cropBottom,
            cropLeft: cropLeft,
            rightMargin: rightMargin
        )
        return refineAndSelectBestMatch(
            previousPixels,
            currentPixels,
            seedOffsets: seeds,
            maximumOffset: maximumOffset,
            cropTop: cropTop,
            cropBottom: cropBottom,
            cropLeft: cropLeft,
            rightMargin: rightMargin
        )
    }

    public static func framesAreStable(_ first: CGImage, _ second: CGImage) -> Bool {
        guard first.width == second.width,
              first.height == second.height,
              let firstPixels = PixelBuffer(first),
              let secondPixels = PixelBuffer(second)
        else { return false }

        let xStep = max(1, first.width / 96)
        let yStep = max(1, first.height / 64)
        var totalDifference: UInt64 = 0
        var samples = 0
        for y in stride(from: 2, to: max(3, first.height - 2), by: yStep) {
            for x in stride(from: 2, to: max(3, first.width - 2), by: xStep) {
                let index = (y * first.width + x) * 4
                totalDifference += UInt64(firstPixels.difference(
                    at: index,
                    versus: secondPixels,
                    at: index
                ))
                samples += 1
            }
        }
        guard samples > 0 else { return false }
        let normalized = Double(totalDifference) / Double(samples * 3 * 255)
        return normalized < 0.0025
    }

    // MARK: - 1D Projection & 2D Edge-Weighted Refinement

    private static func topProjectionCandidates(
        _ previous: PixelBuffer,
        _ current: PixelBuffer,
        maximumOffset: Int,
        cropTop: Int,
        cropBottom: Int,
        cropLeft: Int,
        rightMargin: Int
    ) -> [Int] {
        let usableWidth = previous.width - cropLeft - rightMargin
        let prevSig = previous.rowSignatures(cropLeft: cropLeft, usableWidth: usableWidth)
        let currSig = current.rowSignatures(cropLeft: cropLeft, usableWidth: usableWidth)
        let scrollableBottom = previous.height - cropBottom
        let minimumOverlap = max(16, (scrollableBottom - cropTop) / 6)

        var scored: [(offset: Int, error: Double)] = []
        scored.reserveCapacity(maximumOffset)

        for offset in 1...maximumOffset {
            let overlapHeight = scrollableBottom - offset - cropTop
            guard overlapHeight >= minimumOverlap else { break }
            var err = 0.0
            for currY in cropTop..<(cropTop + overlapHeight) {
                let prevY = currY + offset
                let a = prevSig[prevY]
                let b = currSig[currY]
                err += abs(a.meanLuminance - b.meanLuminance)
                    + abs(a.meanGradient - b.meanGradient) * 2.5
            }
            scored.append((offset, err / Double(overlapHeight)))
        }

        scored.sort { $0.error < $1.error }
        var picks: [Int] = []
        for entry in scored {
            if picks.allSatisfy({ abs($0 - entry.offset) >= 6 }) {
                picks.append(entry.offset)
                if picks.count >= 5 {
                    break
                }
            }
        }
        return picks
    }

    private static func refineAndSelectBestMatch(
        _ previous: PixelBuffer,
        _ current: PixelBuffer,
        seedOffsets: [Int],
        maximumOffset: Int,
        cropTop: Int,
        cropBottom: Int,
        cropLeft: Int,
        rightMargin: Int
    ) -> ScrollingCaptureMatch? {
        var evaluated = Set<Int>()
        var bestOffset = 0
        var bestError = Double.greatestFiniteMagnitude

        for seed in seedOffsets {
            let low = max(1, seed - 4)
            let high = min(maximumOffset, seed + 4)
            for candidate in low...high where evaluated.insert(candidate).inserted {
                let error = edgeWeightedAlignmentError(
                    previous,
                    current,
                    offset: candidate,
                    cropTop: cropTop,
                    cropBottom: cropBottom,
                    cropLeft: cropLeft,
                    rightMargin: rightMargin
                )
                if error < bestError {
                    bestError = error
                    bestOffset = candidate
                }
            }
        }

        guard bestOffset > 0, bestError.isFinite, bestError <= maximumAcceptedError else {
            return nil
        }

        let seam = findOptimalSeamRow(
            previous,
            current,
            offset: bestOffset,
            cropTop: cropTop,
            cropBottom: cropBottom,
            cropLeft: cropLeft,
            rightMargin: rightMargin
        )
        guard seam.localError <= maximumSeamBandError else {
            return nil
        }

        return ScrollingCaptureMatch(
            verticalOffset: bestOffset,
            confidence: max(0, min(1, 1 - bestError / maximumAcceptedError)),
            leftMargin: cropLeft,
            rightMargin: rightMargin,
            seamYInCurrent: seam.row,
            frozenFooterHeight: cropBottom
        )
    }

    private static func edgeWeightedAlignmentError(
        _ previous: PixelBuffer,
        _ current: PixelBuffer,
        offset: Int,
        cropTop: Int,
        cropBottom: Int,
        cropLeft: Int,
        rightMargin: Int
    ) -> Double {
        let scrollableBottom = previous.height - cropBottom
        let overlapHeight = scrollableBottom - offset - cropTop
        let usableWidth = previous.width - cropLeft - rightMargin
        guard overlapHeight > max(12, (scrollableBottom - cropTop) / 6), usableWidth > 20 else {
            return .greatestFiniteMagnitude
        }

        let startX = max(2, cropLeft + 2)
        let endX = min(previous.width - 2, cropLeft + usableWidth - 2)
        let xStep = max(2, usableWidth / 160)
        // Use dense row sampling (yStep = 1 for modest overlaps, at most 2 for tall Retina views)
        let yStep = overlapHeight > 700 ? 2 : 1
        var weightedDiffSum = 0.0
        var weightSum = 0.0

        for currentY in stride(from: cropTop, to: cropTop + overlapHeight, by: yStep) {
            let previousY = currentY + offset
            var prevLum = current.luminance(x: startX, y: currentY)
            for x in stride(from: startX, to: max(startX + 1, endX), by: xStep) {
                let previousIndex = (previousY * previous.width + x) * 4
                let currentIndex = (currentY * current.width + x) * 4
                let diff = Double(previous.difference(
                    at: previousIndex,
                    versus: current,
                    at: currentIndex
                ))
                let currLum = current.luminance(x: x, y: currentY)
                let edgeStrength = abs(currLum - prevLum)
                prevLum = currLum
                // Emphasize text strokes and UI edges over flat white background.
                let weight = edgeStrength >= 14 ? 3.0 : 1.0
                weightedDiffSum += diff * weight
                weightSum += weight
            }
        }
        guard weightSum > 0 else { return .greatestFiniteMagnitude }
        return weightedDiffSum / (weightSum * 3 * 255)
    }

    /// Searches the lower half of the overlap band for the cleanest horizontal cut row:
    /// lowest pixel error between frames + lowest horizontal edge energy (preferring blank lines).
    private static func findOptimalSeamRow(
        _ previous: PixelBuffer,
        _ current: PixelBuffer,
        offset: Int,
        cropTop: Int,
        cropBottom: Int,
        cropLeft: Int,
        rightMargin: Int
    ) -> (row: Int, localError: Double) {
        let scrollableBottom = previous.height - cropBottom
        let overlapStart = cropTop
        let overlapEnd = scrollableBottom - offset
        guard overlapEnd > overlapStart + 4 else {
            return (max(cropTop, overlapEnd), 0)
        }

        let usableWidth = previous.width - cropLeft - rightMargin
        let startX = max(2, cropLeft + 2)
        let endX = min(previous.width - 2, cropLeft + usableWidth - 2)
        let xStep = max(2, usableWidth / 120)
        // Search the lower 60% of the overlap region so we keep high-confidence content
        // from the previous frame while avoiding cutting at the very bottom edge.
        let searchStart = overlapStart + max(2, (overlapEnd - overlapStart) * 2 / 5)
        let searchEnd = max(searchStart + 1, overlapEnd - 2)

        var bestRow = overlapEnd
        var bestScore = Double.greatestFiniteMagnitude
        var bestRowError = Double.greatestFiniteMagnitude

        for currY in searchStart..<searchEnd {
            let prevY = currY + offset
            var diffSum = 0
            var gradSum = 0
            var samples = 0
            var prevLum = current.luminance(x: startX, y: currY)
            for x in stride(from: startX, to: max(startX + 1, endX), by: xStep) {
                let prevIndex = (prevY * previous.width + x) * 4
                let currIndex = (currY * current.width + x) * 4
                diffSum += previous.difference(at: prevIndex, versus: current, at: currIndex)
                let lum = current.luminance(x: x, y: currY)
                gradSum += abs(lum - prevLum)
                prevLum = lum
                samples += 1
            }
            guard samples > 0 else { continue }
            let rowError = Double(diffSum) / Double(samples * 3 * 255)
            let rowGradient = Double(gradSum) / Double(samples * 255)
            // Strongly prefer zero-error rows, and among tied rows prefer blank/low-gradient rows.
            let score = rowError + rowGradient * 0.08
            if score < bestScore {
                bestScore = score
                bestRow = currY
                bestRowError = rowError
            }
        }

        return (bestRow, bestRowError)
    }
}
