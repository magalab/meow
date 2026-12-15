import CoreGraphics
import Foundation

public actor ScrollingCaptureProcessor {
    private let configuration: ScrollingCaptureProcessorConfiguration
    private let stitcher: ScrollingCaptureStitcher
    private var referenceFrame: CGImage
    private var receivedFrameCount = 1
    private var appendedStripCount = 0
    private var consecutiveFailures = 0
    private var consecutiveStableFrames = 0
    private var frozenHeaderCandidates: [Int] = []
    private var confirmedFrozenHeaderHeight = 0
    private var headerDetectionSettled = false
    private var frozenFooterCandidates: [Int] = []
    private var confirmedFrozenFooterHeight = 0
    private var footerDetectionSettled = false
    private var leftSidebarCropCandidates: [Int] = []
    private var confirmedLeftSidebarCrop = 0
    private var leftSidebarDetectionSettled = false
    private var rightSidebarCropCandidates: [Int] = []
    private var confirmedRightSidebarCrop = 0
    private var rightSidebarDetectionSettled = false
    private var latestConfidence = 0.0

    public init(firstFrame: CGImage, configuration: ScrollingCaptureProcessorConfiguration) {
        self.configuration = configuration
        referenceFrame = firstFrame
        stitcher = ScrollingCaptureStitcher(
            firstFrame: firstFrame,
            maximumHeight: configuration.maximumHeightPixels,
            maximumPixels: configuration.maximumTotalPixels
        )
    }

    public func initialProgress(isAutoScrolling: Bool) -> ScrollingCaptureProgress {
        progress(state: .capturing, isAutoScrolling: isAutoScrolling)
    }

    public func process(
        _ frame: CGImage,
        isAutoScrolling: Bool
    ) -> ScrollingCaptureProcessOutcome {
        receivedFrameCount += 1
        if ScrollingCaptureMatcher.framesAreStable(referenceFrame, frame) {
            consecutiveStableFrames += 1
            consecutiveFailures = 0
            latestConfidence = 1
            let currentProgress = progress(
                state: isAutoScrolling && consecutiveStableFrames >= 3 ? .finishing : .capturing,
                isAutoScrolling: isAutoScrolling
            )
            if isAutoScrolling, consecutiveStableFrames >= 3 {
                return .reachedLimit(.completed, currentProgress)
            }
            return .waiting(currentProgress)
        }
        consecutiveStableFrames = 0

        let probedHorizontal = ScrollingCaptureMatcher.staticHorizontalMargins(
            previous: referenceFrame,
            current: frame,
            frozenHeaderHeight: confirmedFrozenHeaderHeight,
            frozenFooterHeight: confirmedFrozenFooterHeight
        )
        let probedHeader: Int
        let probedFooter: Int
        if configuration.automaticallyDetectFrozenHeader {
            probedHeader = confirmedFrozenHeaderHeight > 0
                ? confirmedFrozenHeaderHeight
                : ScrollingCaptureMatcher.frozenHeaderHeight(
                    previous: referenceFrame,
                    current: frame,
                    leftMargin: probedHorizontal.matchLeft,
                    rightMargin: probedHorizontal.matchRight
                )
            probedFooter = confirmedFrozenFooterHeight > 0
                ? confirmedFrozenFooterHeight
                : ScrollingCaptureMatcher.frozenFooterHeight(
                    previous: referenceFrame,
                    current: frame,
                    leftMargin: probedHorizontal.matchLeft,
                    rightMargin: probedHorizontal.matchRight
                )
        } else {
            probedHeader = 0
            probedFooter = 0
        }

        let effectiveHorizontal = ScrollingCaptureHorizontalMargins(
            matchLeft: max(confirmedLeftSidebarCrop, probedHorizontal.matchLeft),
            matchRight: max(confirmedRightSidebarCrop, probedHorizontal.matchRight),
            cropLeft: confirmedLeftSidebarCrop > 0 ? confirmedLeftSidebarCrop : probedHorizontal.cropLeft,
            cropRight: confirmedRightSidebarCrop > 0 ? confirmedRightSidebarCrop : probedHorizontal.cropRight
        )

        guard let match = ScrollingCaptureMatcher.match(
            previous: referenceFrame,
            current: frame,
            frozenHeaderHeight: probedHeader,
            frozenFooterHeight: probedFooter,
            horizontalMargins: effectiveHorizontal
        ) else {
            consecutiveFailures += 1
            latestConfidence = 0
            let state: ScrollingCaptureState = consecutiveFailures >= 8 ? .paused : .capturing
            let currentProgress = progress(state: state, isAutoScrolling: isAutoScrolling)
            return consecutiveFailures >= 8 ? .paused(currentProgress) : .waiting(currentProgress)
        }
        consecutiveFailures = 0

        let minimumUsefulShift = max(4, frame.height / 10)
        guard match.verticalOffset >= minimumUsefulShift else {
            latestConfidence = match.confidence
            return .waiting(progress(state: .capturing, isAutoScrolling: isAutoScrolling))
        }

        if configuration.automaticallyDetectFrozenHeader {
            if !headerDetectionSettled {
                recordFrozenHeaderCandidate(probedHeader)
            }
            if !footerDetectionSettled {
                recordFrozenFooterCandidate(probedFooter)
            }
            if !leftSidebarDetectionSettled {
                recordLeftSidebarCropCandidate(probedHorizontal.cropLeft)
            }
            if !rightSidebarDetectionSettled {
                recordRightSidebarCropCandidate(probedHorizontal.cropRight)
            }
            stitcher.setHorizontalCrop(
                left: confirmedLeftSidebarCrop,
                right: confirmedRightSidebarCrop
            )
        }

        let activeFooterHeight = confirmedFrozenFooterHeight > 0 ? confirmedFrozenFooterHeight : probedFooter
        switch stitcher.appendFrame(
            frame,
            offset: match.verticalOffset,
            seamYInCurrent: match.seamYInCurrent,
            frozenFooterHeight: activeFooterHeight
        ) {
        case .appended:
            referenceFrame = frame
            appendedStripCount += 1
            consecutiveFailures = 0
            consecutiveStableFrames = 0
            latestConfidence = match.confidence
            return .appended(progress(state: .capturing, isAutoScrolling: isAutoScrolling))
        case .maximumHeight:
            return .reachedLimit(
                .maximumHeight,
                progress(state: .finishing, isAutoScrolling: false)
            )
        case .maximumPixels:
            return .reachedLimit(
                .maximumPixels,
                progress(state: .finishing, isAutoScrolling: false)
            )
        case .invalidFrame:
            consecutiveFailures += 1
            let currentProgress = progress(state: .paused, isAutoScrolling: false)
            return .paused(currentProgress)
        }
    }

    public func progress(state: ScrollingCaptureState, isAutoScrolling: Bool) -> ScrollingCaptureProgress {
        ScrollingCaptureProgress(
            receivedFrameCount: receivedFrameCount,
            stitchedStripCount: appendedStripCount,
            pixelSize: stitcher.pixelSize,
            latestMatchConfidence: latestConfidence,
            isAutoScrolling: isAutoScrolling,
            state: state
        )
    }

    public func makePreview() -> CGImage? {
        stitcher.makePreview()
    }

    public func makeFinalImage(
        maximumPixels: Int = 20_000_000
    ) -> ScrollingCaptureFinalImage? {
        let pixelSize = stitcher.pixelSize
        let pixelCount = Double(pixelSize.width) * Double(pixelSize.height)
        if maximumPixels > 0, pixelCount > Double(maximumPixels) {
            guard let image = stitcher.makeReducedImage(maximumPixels: maximumPixels) else {
                return nil
            }
            return ScrollingCaptureFinalImage(image: image, isReduced: true)
        }
        if let image = stitcher.makeImage() {
            return ScrollingCaptureFinalImage(image: image, isReduced: false)
        }
        guard let image = stitcher.makeReducedImage(maximumPixels: maximumPixels) else {
            return nil
        }
        return ScrollingCaptureFinalImage(image: image, isReduced: true)
    }

    public func resumeAfterPause() {
        consecutiveFailures = 0
        consecutiveStableFrames = 0
    }

    private func recordFrozenHeaderCandidate(_ candidate: Int) {
        frozenHeaderCandidates.append(candidate)
        guard frozenHeaderCandidates.count >= 2 else { return }
        let recent = Array(frozenHeaderCandidates.suffix(2))
        guard let minimum = recent.min(), let maximum = recent.max() else { return }
        if minimum >= 10, maximum - minimum <= 6 {
            confirmedFrozenHeaderHeight = minimum
            headerDetectionSettled = true
        } else if frozenHeaderCandidates.count >= 3 {
            confirmedFrozenHeaderHeight = 0
            headerDetectionSettled = true
        }
    }

    private func recordFrozenFooterCandidate(_ candidate: Int) {
        frozenFooterCandidates.append(candidate)
        guard frozenFooterCandidates.count >= 2 else { return }
        let recent = Array(frozenFooterCandidates.suffix(2))
        guard let minimum = recent.min(), let maximum = recent.max() else { return }
        if minimum >= 10, maximum - minimum <= 6 {
            confirmedFrozenFooterHeight = minimum
            footerDetectionSettled = true
        } else if frozenFooterCandidates.count >= 3 {
            confirmedFrozenFooterHeight = 0
            footerDetectionSettled = true
        }
    }

    private func recordLeftSidebarCropCandidate(_ candidate: Int) {
        leftSidebarCropCandidates.append(candidate)
        guard leftSidebarCropCandidates.count >= 2 else { return }
        let recent = Array(leftSidebarCropCandidates.suffix(2))
        guard let minimum = recent.min(), let maximum = recent.max() else { return }
        if minimum >= 24, maximum - minimum <= 12 {
            confirmedLeftSidebarCrop = maximum
            leftSidebarDetectionSettled = true
        } else if leftSidebarCropCandidates.count >= 3 {
            confirmedLeftSidebarCrop = 0
            leftSidebarDetectionSettled = true
        }
    }

    private func recordRightSidebarCropCandidate(_ candidate: Int) {
        rightSidebarCropCandidates.append(candidate)
        guard rightSidebarCropCandidates.count >= 2 else { return }
        let recent = Array(rightSidebarCropCandidates.suffix(2))
        guard let minimum = recent.min(), let maximum = recent.max() else { return }
        if minimum >= 24, maximum - minimum <= 12 {
            confirmedRightSidebarCrop = maximum
            rightSidebarDetectionSettled = true
        } else if rightSidebarCropCandidates.count >= 3 {
            confirmedRightSidebarCrop = 0
            rightSidebarDetectionSettled = true
        }
    }
}
