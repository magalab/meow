import CoreGraphics
import Foundation

enum WhiteboardAlignment: CaseIterable, Sendable {
    case left
    case centerX
    case right
    case top
    case centerY
    case bottom
}

enum WhiteboardDistribution: CaseIterable, Sendable {
    case horizontal
    case vertical
}

extension WhiteboardSession {
    func alignSelected(_ alignment: WhiteboardAlignment) {
        let selected = document.elements.filter { selectedElementIDs.contains($0.id) }
        guard selected.count >= 2,
              let groupBounds = WhiteboardGeometry.selectionBounds(for: selected)
        else { return }

        mutateElements { elements in
            for index in elements.indices where selectedElementIDs.contains(elements[index].id) {
                let bounds = WhiteboardGeometry.renderedBounds(for: elements[index])
                var dx: CGFloat = 0
                var dy: CGFloat = 0
                switch alignment {
                case .left:
                    dx = groupBounds.minX - bounds.minX
                case .centerX:
                    dx = groupBounds.midX - bounds.midX
                case .right:
                    dx = groupBounds.maxX - bounds.maxX
                case .top:
                    dy = groupBounds.minY - bounds.minY
                case .centerY:
                    dy = groupBounds.midY - bounds.midY
                case .bottom:
                    dy = groupBounds.maxY - bounds.maxY
                }
                guard abs(dx) > 0.01 || abs(dy) > 0.01 else { continue }
                translateElement(&elements[index], dx: dx, dy: dy)
            }
        }
    }

    func distributeSelected(_ distribution: WhiteboardDistribution) {
        let selectedIndices = document.elements.indices.filter {
            selectedElementIDs.contains(document.elements[$0].id)
        }
        guard selectedIndices.count >= 3 else { return }

        mutateElements { elements in
            let entries = selectedIndices.map { index in
                (index: index, bounds: WhiteboardGeometry.renderedBounds(for: elements[index]))
            }
            switch distribution {
            case .horizontal:
                let sorted = entries.sorted { $0.bounds.minX < $1.bounds.minX }
                guard let first = sorted.first, let last = sorted.last else { return }
                let totalSpan = last.bounds.maxX - first.bounds.minX
                let sumWidths = sorted.reduce(CGFloat(0)) { $0 + $1.bounds.width }
                let gap = (totalSpan - sumWidths) / CGFloat(sorted.count - 1)
                var cursorX = first.bounds.minX
                for item in sorted {
                    let dx = cursorX - item.bounds.minX
                    if abs(dx) > 0.01 {
                        translateElement(&elements[item.index], dx: dx, dy: 0)
                    }
                    cursorX += item.bounds.width + gap
                }
            case .vertical:
                let sorted = entries.sorted { $0.bounds.minY < $1.bounds.minY }
                guard let first = sorted.first, let last = sorted.last else { return }
                let totalSpan = last.bounds.maxY - first.bounds.minY
                let sumHeights = sorted.reduce(CGFloat(0)) { $0 + $1.bounds.height }
                let gap = (totalSpan - sumHeights) / CGFloat(sorted.count - 1)
                var cursorY = first.bounds.minY
                for item in sorted {
                    let dy = cursorY - item.bounds.minY
                    if abs(dy) > 0.01 {
                        translateElement(&elements[item.index], dx: 0, dy: dy)
                    }
                    cursorY += item.bounds.height + gap
                }
            }
        }
    }

    private func translateElement(_ element: inout WhiteboardElement, dx: CGFloat, dy: CGFloat) {
        element.origin.x += dx
        element.origin.y += dy
        element.points = element.points.map {
            WhiteboardPoint(x: $0.x + dx, y: $0.y + dy)
        }
        element.updatedAt = Date()
    }
}
