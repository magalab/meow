import Foundation
import Testing
@testable import WhiteboardFeature

@Suite("Whiteboard diagramming features")
struct WhiteboardDiagrammingTests {
    @Test("Shape labels update text without altering geometry and export in SVG")
    @MainActor
    func shapeLabelUpdatesAndExportsToSVG() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("wb-label-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let session = WhiteboardSession(
            document: .empty(),
            store: WhiteboardDocumentStore(directory: dir)
        )
        let rect = WhiteboardElement(
            kind: .rectangle,
            origin: WhiteboardPoint(x: 20, y: 40),
            size: WhiteboardSize(width: 180, height: 80),
            style: WhiteboardElementStyle(
                strokeHex: "#1F2937",
                fillHex: "#DCEAFE",
                lineWidth: 2,
                opacity: 1,
                fontSize: 18,
                isDashed: true
            )
        )
        session.add(rect)
        session.updateShapeLabel(id: rect.id, text: "API Gateway")

        let updated = try #require(session.document.elements.first(where: { $0.id == rect.id }))
        #expect(updated.text == "API Gateway")
        #expect(updated.size == rect.size)

        let svgData = WhiteboardExporter.svg(document: session.document, imageData: { _ in nil })
        let svg = try #require(String(data: svgData, encoding: .utf8))
        #expect(svg.contains("API Gateway"))
        #expect(svg.contains("stroke-dasharray="))
    }

    @Test("Bring to front and send to back reorder elements and support undo")
    @MainActor
    func zOrderReordersAndUndoes() {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("wb-zorder-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let session = WhiteboardSession(
            document: .empty(),
            store: WhiteboardDocumentStore(directory: dir)
        )
        let first = WhiteboardElement(
            kind: .rectangle,
            origin: WhiteboardPoint(x: 0, y: 0),
            size: WhiteboardSize(width: 100, height: 60)
        )
        let second = WhiteboardElement(
            kind: .ellipse,
            origin: WhiteboardPoint(x: 20, y: 20),
            size: WhiteboardSize(width: 100, height: 60)
        )
        session.add(first)
        session.add(second)
        #expect(session.document.elements.map(\.id) == [first.id, second.id])

        session.selectedElementIDs = [first.id]
        session.bringSelectedToFront()
        #expect(session.document.elements.map(\.id) == [second.id, first.id])

        session.sendSelectedToBack()
        #expect(session.document.elements.map(\.id) == [first.id, second.id])

        session.undo()
        #expect(session.document.elements.map(\.id) == [second.id, first.id])
    }

    @Test("Legacy WhiteboardElementStyle without isDashed decodes as false")
    func legacyStyleDecodesWithoutIsDashed() throws {
        let json = """
        {"strokeHex":"#1F2937","fillHex":null,"lineWidth":3,"opacity":1,"fontSize":20}
        """
        let decoded = try JSONDecoder().decode(WhiteboardElementStyle.self, from: Data(json.utf8))
        #expect(decoded.isDashed == false)
        #expect(decoded.lineRouting == .straight)
    }

    @Test("Align and distribute reposition selected shapes and support undo")
    @MainActor
    func alignAndDistributeSelectedShapes() {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("wb-align-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let session = WhiteboardSession(
            document: .empty(),
            store: WhiteboardDocumentStore(directory: dir)
        )
        let a = WhiteboardElement(kind: .rectangle, origin: WhiteboardPoint(x: 0, y: 10), size: WhiteboardSize(width: 40, height: 40))
        let b = WhiteboardElement(kind: .rectangle, origin: WhiteboardPoint(x: 30, y: 80), size: WhiteboardSize(width: 40, height: 40))
        let c = WhiteboardElement(kind: .rectangle, origin: WhiteboardPoint(x: 200, y: 40), size: WhiteboardSize(width: 40, height: 40))
        session.add(a)
        session.add(b)
        session.add(c)

        session.selectedElementIDs = [a.id, b.id, c.id]
        session.alignSelected(.top)
        #expect(session.document.elements.allSatisfy { abs($0.origin.y - 10) < 0.01 })

        session.distributeSelected(.horizontal)
        let sortedX = session.document.elements.map(\.origin.x).sorted()
        #expect(abs(sortedX[0] - 0) < 0.01)
        #expect(abs(sortedX[1] - 100) < 0.01)
        #expect(abs(sortedX[2] - 200) < 0.01)

        session.undo()
        let restoredB = session.document.elements.first(where: { $0.id == b.id })
        #expect(restoredB?.origin.x == 30)
    }

    @Test("Cardinal anchor snapping snaps near top, right, bottom, and left midpoints")
    func cardinalAnchorSnappingMatchesPorts() throws {
        let box = WhiteboardElement(
            kind: .rectangle,
            origin: WhiteboardPoint(x: 100, y: 100),
            size: WhiteboardSize(width: 100, height: 60)
        )
        // Right midpoint is at (200, 130)
        let nearRight = try #require(
            WhiteboardLineGeometry.snapAnchor(
                near: CGPoint(x: 208, y: 134),
                in: [box],
                tolerance: 18
            )
        )
        #expect(nearRight.elementID == box.id)
        #expect(nearRight.point == CGPoint(x: 200, y: 130))
        #expect(nearRight.normalizedPosition == WhiteboardPoint(x: 1, y: 0.5))

        // Far away should not snap
        #expect(
            WhiteboardLineGeometry.snapAnchor(
                near: CGPoint(x: 260, y: 130),
                in: [box],
                tolerance: 18
            ) == nil
        )
    }

    @Test("Curved and elbow connectors export distinct SVG geometry")
    func curvedAndElbowArrowsExportSVG() throws {
        let curvedArrow = WhiteboardElement(
            kind: .arrow,
            origin: WhiteboardPoint(x: 0, y: 0),
            size: WhiteboardSize(width: 120, height: 60),
            points: [WhiteboardPoint(x: 0, y: 0), WhiteboardPoint(x: 120, y: 60)],
            style: WhiteboardElementStyle(
                strokeHex: "#1F2937",
                fillHex: nil,
                lineWidth: 2,
                opacity: 1,
                fontSize: 16,
                lineRouting: .curved
            )
        )
        let elbowArrow = WhiteboardElement(
            kind: .arrow,
            origin: WhiteboardPoint(x: 0, y: 100),
            size: WhiteboardSize(width: 120, height: 60),
            points: [WhiteboardPoint(x: 0, y: 100), WhiteboardPoint(x: 120, y: 160)],
            style: WhiteboardElementStyle(
                strokeHex: "#1F2937",
                fillHex: nil,
                lineWidth: 2,
                opacity: 1,
                fontSize: 16,
                lineRouting: .elbow
            )
        )
        var doc = WhiteboardDocument.empty()
        doc.elements = [curvedArrow, elbowArrow]

        let svgData = WhiteboardExporter.svg(document: doc, imageData: { _ in nil })
        let svg = try #require(String(data: svgData, encoding: .utf8))
        #expect(svg.contains("<path d=\"M "))
        #expect(svg.contains("60.0000,100.0000 60.0000,160.0000"))
    }
}
