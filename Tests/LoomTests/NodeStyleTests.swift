import SwiftUI
import XCTest

@testable import Loom

private extension NodeID {
    static let first = NodeID("first")
    static let second = NodeID("second")
    static let third = NodeID("third")
}

private struct StyledFigure: Figure {
    var arrangement: some FigureElement {
        Column {
            Row {
                TextNode(.first, title: "First")
                    .nodeStyle(NodeStyle(fill: .blue))
                TextNode(.second, title: "Second")
            }
            .nodeStyle(NodeStyle(fill: .orange))
            Row {
                Empty()
                TextNode(.third, title: "Third")
            }
        }
    }
}

final class NodeStyleTests: XCTestCase {
    /// A style is how a node looks, not where it is or what it is called, so
    /// styling an element leaves the arrangement exactly as it was.
    func test_aStyleLeavesTheTreeAlone() {
        XCTAssertEqual(
            StyledFigure().arrangement.placements,
            [
                .group(
                    .vertical,
                    [
                        .group(.horizontal, [.node(.first), .node(.second)]),
                        .group(.horizontal, [.gap, .node(.third)]),
                    ]
                )
            ]
        )
    }

    /// A fill is any shape style, for a node and for a cluster alike, and is
    /// changed as shortly as a colour is.
    @MainActor
    func test_aGradientFillsANodeAndACluster() throws {
        struct Boxed: Figure {
            var arrangement: some FigureElement {
                Cluster(.second) {
                    Row { TextNode(.first, title: "") }
                }
            }
        }

        let gradient = LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)
        let figure = FigureView(Boxed())
            .nodeStyle(NodeStyle(fill: gradient, minWidth: 200))
            .clusterStyle(.standard.with { $0.fill = .linearGradient(colors: [.blue, .red], startPoint: .leading, endPoint: .trailing) })
            .frame(width: 300, height: 200)
        let renderer = ImageRenderer(content: figure)
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))

        /// How much redder than blue it is there, across the middle.
        func redness(_ x: Int) throws -> CGFloat {
            let color = try XCTUnwrap(bitmap.colorAt(x: x, y: 100))
            return color.redComponent - color.blueComponent
        }
        // The node is 200 points wide in the middle, the cluster 22 wider on
        // each side.
        XCTAssertGreaterThan(try redness(60), 0.3)
        XCTAssertLessThan(try redness(240), -0.3)
        XCTAssertLessThan(try redness(38), -0.3)
        XCTAssertGreaterThan(try redness(262), 0.3)
    }
}
