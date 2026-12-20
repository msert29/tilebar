import XCTest
import CoreGraphics
@testable import TilebarCore

final class DockLayoutMathTests: XCTestCase {

    func testTileWidthsAcrossSizesAndPresets() {
        // Regular height = 88 pt, gap = 8 pt
        XCTAssertEqual(DockLayoutMath.tileWidth(for: .s1, tileHeight: 88), 88)
        XCTAssertEqual(DockLayoutMath.tileWidth(for: .s2, tileHeight: 88), 184) // 88*2 + 8
        XCTAssertEqual(DockLayoutMath.tileWidth(for: .s3, tileHeight: 88), 280) // 88*3 + 16

        // Compact height = 64 pt
        XCTAssertEqual(DockLayoutMath.tileWidth(for: .s1, tileHeight: 64), 64)
        XCTAssertEqual(DockLayoutMath.tileWidth(for: .s2, tileHeight: 64), 136)

        // Large height = 104 pt
        XCTAssertEqual(DockLayoutMath.tileWidth(for: .s1, tileHeight: 104), 104)
        XCTAssertEqual(DockLayoutMath.tileWidth(for: .s3, tileHeight: 104), 328)
    }

    func testOverflowClampsToDisplayWidthMinus40() {
        let manyWidgets = (0..<12).map { _ in WidgetInstance(kind: "weather.today", size: .s2) }
        let metrics = DockLayoutMath.dockMetrics(for: manyWidgets, tileHeight: 88, displayWidth: 1440)
        XCTAssertTrue(metrics.overflowsHorizontally)
        XCTAssertEqual(metrics.visibleDockWidth, 1400) // 1440 - 40
        XCTAssertEqual(metrics.dockHeight, 104) // 88 + 16 padding

        let smallSet = [WidgetInstance(kind: "system.battery", size: .s1)]
        let smallMetrics = DockLayoutMath.dockMetrics(for: smallSet, tileHeight: 88, displayWidth: 1440)
        XCTAssertFalse(smallMetrics.overflowsHorizontally)
        XCTAssertEqual(smallMetrics.visibleDockWidth, 104)
    }

    func testBottomTopAndFloatingPositioning() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let visibleWithDock = CGRect(x: 0, y: 74, width: 1512, height: 870) // 74 pt Dock + 38 pt Menu Bar
        let visibleAutoHiddenDock = CGRect(x: 0, y: 0, width: 1512, height: 944)
        let dockSize = CGSize(width: 600, height: 148)

        // Bottom above visible system Dock
        let bottomAboveDock = DockLayoutMath.dockFrame(
            position: .bottom,
            dockSize: dockSize,
            screenFrame: screen,
            visibleFrame: visibleWithDock
        )
        XCTAssertEqual(bottomAboveDock.minY, 82) // 74 + 8
        XCTAssertEqual(bottomAboveDock.midX, 756, accuracy: 1)

        // Bottom at screen edge when macOS Dock auto-hides
        let bottomEdge = DockLayoutMath.dockFrame(
            position: .bottom,
            dockSize: dockSize,
            screenFrame: screen,
            visibleFrame: visibleAutoHiddenDock
        )
        XCTAssertEqual(bottomEdge.minY, 8)

        // Top just below menu bar
        let topFrame = DockLayoutMath.dockFrame(
            position: .top,
            dockSize: dockSize,
            screenFrame: screen,
            visibleFrame: visibleWithDock
        )
        XCTAssertEqual(topFrame.maxY, visibleWithDock.maxY - 8)

        // Floating clamps out-of-bounds coordinates back onto display
        let floating = DockLayoutMath.dockFrame(
            position: .floating,
            dockSize: dockSize,
            screenFrame: screen,
            visibleFrame: visibleWithDock,
            savedFloatingOrigin: CGPoint(x: 9999, y: -500)
        )
        XCTAssertLessThanOrEqual(floating.maxX, visibleWithDock.maxX - 8)
        XCTAssertGreaterThanOrEqual(floating.minY, visibleWithDock.minY + 8)
    }

    func testLeftMountedSystemDockAndHorizontalAlignmentAndDot() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        // macOS Dock on the left edge (72 pt wide), bottom edge completely free!
        let visibleLeftDock = CGRect(x: 72, y: 0, width: 1440, height: 944)
        let dockSize = CGSize(width: 500, height: 148)

        XCTAssertEqual(DockLayoutMath.detectSystemDockEdge(screenFrame: screen, visibleFrame: visibleLeftDock), .left)

        // Bottom center sits at bottom edge (minY == 8) centered inside remaining visibleFrame
        let bottomCenter = DockLayoutMath.dockFrame(
            position: .bottom,
            alignment: .center,
            dockSize: dockSize,
            screenFrame: screen,
            visibleFrame: visibleLeftDock
        )
        XCTAssertEqual(bottomCenter.minY, 8)
        XCTAssertEqual(bottomCenter.midX, visibleLeftDock.midX, accuracy: 1)

        // Bottom left clears the left macOS Dock (minX == 72 + 20)
        let bottomLeft = DockLayoutMath.dockFrame(
            position: .bottom,
            alignment: .left,
            dockSize: dockSize,
            screenFrame: screen,
            visibleFrame: visibleLeftDock
        )
        XCTAssertEqual(bottomLeft.minX, 92)
        XCTAssertEqual(bottomLeft.minY, 8)

        // Bottom right aligns flush to right edge minus margin
        let bottomRight = DockLayoutMath.dockFrame(
            position: .bottom,
            alignment: .right,
            dockSize: dockSize,
            screenFrame: screen,
            visibleFrame: visibleLeftDock
        )
        XCTAssertEqual(bottomRight.maxX, visibleLeftDock.maxX - 20)

        // Collapsed dot frame sits at bottom center with compact size
        let dot = DockLayoutMath.collapsedDotFrame(
            position: .bottom,
            alignment: .center,
            screenFrame: screen,
            visibleFrame: visibleLeftDock
        )
        XCTAssertEqual(dot.size, DockLayoutMath.dotPanelSize)
        XCTAssertEqual(dot.minY, 4)
        XCTAssertEqual(dot.midX, visibleLeftDock.midX, accuracy: 1)
    }
}
