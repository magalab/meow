import CoreGraphics
import Foundation

enum WhiteboardLineRouting: String, Codable, CaseIterable, Sendable {
    case straight
    case curved
    case elbow
}

struct WhiteboardSnapMatch: Equatable, Sendable {
    let elementID: UUID
    let point: CGPoint
    let normalizedPosition: WhiteboardPoint
}

enum WhiteboardLineGeometry {
    static let cardinalAnchors: [WhiteboardPoint] = [
        WhiteboardPoint(x: 0.5, y: 0.0), // Top center
        WhiteboardPoint(x: 1.0, y: 0.5), // Right center
        WhiteboardPoint(x: 0.5, y: 1.0), // Bottom center
        WhiteboardPoint(x: 0.0, y: 0.5), // Left center
    ]

    /// Finds the nearest cardinal anchor (top/right/bottom/left midpoint) on any bindable
    /// shape within `tolerance` scene units of `point`.
    static func snapAnchor(
        near point: CGPoint,
        in elements: [WhiteboardElement],
        tolerance: CGFloat
    ) -> WhiteboardSnapMatch? {
        var bestMatch: WhiteboardSnapMatch?
        var bestDistance = tolerance

        for element in elements.reversed() where isSnapTarget(element) {
            let frame = element.frame
            let center = CGPoint(x: frame.midX, y: frame.midY)
            for normalized in cardinalAnchors {
                let unrotated = CGPoint(
                    x: frame.minX + frame.width * normalized.x,
                    y: frame.minY + frame.height * normalized.y
                )
                let worldPoint = WhiteboardGeometry.rotated(
                    unrotated,
                    around: center,
                    by: CGFloat(element.rotation)
                )
                let distance = hypot(point.x - worldPoint.x, point.y - worldPoint.y)
                if distance <= bestDistance {
                    bestDistance = distance
                    bestMatch = WhiteboardSnapMatch(
                        elementID: element.id,
                        point: worldPoint,
                        normalizedPosition: normalized
                    )
                }
            }
        }

        return bestMatch
    }

    static func isSnapTarget(_ element: WhiteboardElement) -> Bool {
        switch element.kind {
        case .rectangle, .ellipse, .diamond, .text, .image:
            return true
        case .arrow, .line, .freehand, .unknown:
            return false
        }
    }

    /// Computes the quadratic Bezier control point for a smooth curved connector.
    static func curveControlPoint(from start: CGPoint, to end: CGPoint) -> CGPoint {
        let mid = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        let dx = end.x - start.x
        let dy = end.y - start.y
        let distance = hypot(dx, dy)
        guard distance > 1 else { return mid }
        let offset = min(90, distance * 0.22)
        // Perpendicular normal
        let nx = -dy / distance
        let ny = dx / distance
        return CGPoint(x: mid.x + nx * offset, y: mid.y + ny * offset)
    }

    /// Computes orthogonal elbow polyline vertices between `start` and `end`.
    static func elbowPoints(from start: CGPoint, to end: CGPoint) -> [CGPoint] {
        let dx = abs(end.x - start.x)
        let dy = abs(end.y - start.y)
        if dx < 2 || dy < 2 {
            return [start, end]
        }
        if dx >= dy {
            let midX = (start.x + end.x) / 2
            return [
                start,
                CGPoint(x: midX, y: start.y),
                CGPoint(x: midX, y: end.y),
                end,
            ]
        } else {
            let midY = (start.y + end.y) / 2
            return [
                start,
                CGPoint(x: start.x, y: midY),
                CGPoint(x: end.x, y: midY),
                end,
            ]
        }
    }

    /// Returns sampled polyline vertices for hit-testing any routing mode.
    static func hitTestPolyline(for element: WhiteboardElement) -> [CGPoint] {
        guard element.points.count >= 2 else { return element.points.map(\.cgPoint) }
        let start = element.points[0].cgPoint
        let end = element.points[element.points.count - 1].cgPoint
        switch element.style.lineRouting {
        case .straight:
            return element.points.map(\.cgPoint)
        case .elbow:
            return elbowPoints(from: start, to: end)
        case .curved:
            let control = curveControlPoint(from: start, to: end)
            let steps = 16
            return (0...steps).map { step in
                let t = CGFloat(step) / CGFloat(steps)
                let omt = 1 - t
                let x = omt * omt * start.x + 2 * omt * t * control.x + t * t * end.x
                let y = omt * omt * start.y + 2 * omt * t * control.y + t * t * end.y
                return CGPoint(x: x, y: y)
            }
        }
    }

    /// Returns the terminal tangent angle (in radians) for drawing arrowheads.
    static func terminalAngle(for element: WhiteboardElement) -> CGFloat {
        guard element.points.count >= 2 else { return 0 }
        let start = element.points[0].cgPoint
        let end = element.points[element.points.count - 1].cgPoint
        switch element.style.lineRouting {
        case .straight:
            let previous = element.points[element.points.count - 2].cgPoint
            return atan2(end.y - previous.y, end.x - previous.x)
        case .curved:
            let control = curveControlPoint(from: start, to: end)
            return atan2(end.y - control.y, end.x - control.x)
        case .elbow:
            let vertices = elbowPoints(from: start, to: end)
            let previous = vertices.count >= 2 ? vertices[vertices.count - 2] : start
            return atan2(end.y - previous.y, end.x - previous.x)
        }
    }
}
