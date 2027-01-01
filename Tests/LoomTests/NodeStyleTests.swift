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

    /// A closure changes the style around a node, and leaves the rest of it.
    ///
    /// Where several do, the one nearest the node has the last word.
    func test_aClosureChangesTheStyleAroundIt() {
        func style(of content: some NodeContent) -> NodeStyle {
            var style = NodeStyle(strokeWidth: 7, minWidth: 50)
            (content as? any StyledContent)?.restyle(&style)
            return style
        }

        let node = TextNode(.first, title: "")
        XCTAssertEqual(style(of: node).minWidth, 50)

        let changed = style(of: node.nodeStyle { $0.minWidth = 90 })
        XCTAssertEqual(changed.minWidth, 90)
        XCTAssertEqual(changed.strokeWidth, 7)

        let replaced = style(of: node.nodeStyle(NodeStyle(minWidth: 90)))
        XCTAssertEqual(replaced.minWidth, 90)
        XCTAssertEqual(replaced.strokeWidth, NodeStyle.standard.strokeWidth)

        let twice = style(
            of: node.nodeStyle { $0.minWidth = 90 }.nodeStyle {
                $0.minWidth = 10
                $0.strokeWidth = 1
            }
        )
        XCTAssertEqual(twice.minWidth, 90)
        XCTAssertEqual(twice.strokeWidth, 1)
    }

    /// The same in a figure, where a closure on a row covers all of it.
    @MainActor
    func test_aClosureChangesARow() throws {
        struct Pair: Figure {
            var arrangement: some FigureElement {
                Row(spacing: 0) {
                    TextNode(.first, title: "").nodeStyle { $0.fill = .blue }
                    TextNode(.second, title: "")
                }
                .nodeStyle { $0.fill = .red }
            }
        }

        let figure = FigureView(Pair())
            .nodeStyle(NodeStyle(fill: .green, minWidth: 100))
            .frame(width: 200, height: 100)
        let renderer = ImageRenderer(content: figure)
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
        let first = try XCTUnwrap(bitmap.colorAt(x: 50, y: 50))
        let second = try XCTUnwrap(bitmap.colorAt(x: 150, y: 50))
        XCTAssertGreaterThan(first.blueComponent, first.redComponent)
        XCTAssertGreaterThan(second.redComponent, second.blueComponent)
    }

    func test_aLineChangesTheFiguresStyleOrReplacesIt() {
        let figure = LineStyle(width: 7)

        let plain = Line(from: .first, to: .second).style(in: figure)
        XCTAssertEqual(plain.width, 7)
        XCTAssertEqual(plain.dash, [])

        let changed = [
            Line(from: .first, to: .second) { $0.dash = [5, 5] },
            Line(from: .first, to: .second, .third) { $0.dash = [5, 5] },
            Line(from: .first, .second, to: .third) { $0.dash = [5, 5] },
            Line(looping: .first.trailing) { $0.dash = [5, 5] },
        ]
        for style in changed.map({ $0.style(in: figure) }) {
            XCTAssertEqual(style.width, 7)
            XCTAssertEqual(style.dash, [5, 5])
        }

        let replaced = Line(from: .first, to: .second, style: .standard).style(in: figure)
        XCTAssertEqual(replaced.width, LineStyle.standard.width)

        let both = Line(from: .first, to: .second, style: LineStyle(width: 3)) { $0.dash = [5, 5] }.style(in: figure)
        XCTAssertEqual(both.width, 3)
        XCTAssertEqual(both.dash, [5, 5])
    }

    /// A closure on a cluster, over the style around it, drawn.
    @MainActor
    func test_aClosureChangesAClustersStyle() throws {
        struct Boxed: Figure {
            var arrangement: some FigureElement {
                Cluster(.second) {
                    TextNode(.first, title: "")
                }
                .clusterStyle { $0.fill = .red }
            }
        }

        let style = ClusterStyle(
            fill: .blue,
            strokeWidth: 0,
            cornerRadius: 0,
            padding: EdgeInsets(top: 40, leading: 40, bottom: 40, trailing: 40)
        )
        let renderer = ImageRenderer(
            content: FigureView(Boxed()).nodeStyle(NodeStyle(minWidth: 100)).clusterStyle(style).frame(width: 300, height: 200)
        )
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
        // Left of the node, in the padding: still the 40 of the style around it.
        let color = try XCTUnwrap(bitmap.colorAt(x: 80, y: 100))
        XCTAssertGreaterThan(color.alphaComponent, 0.9)
        XCTAssertGreaterThan(color.redComponent, color.blueComponent)
    }
}
