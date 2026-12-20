import Foundation
import CoreGraphics

/// Pure layout math for Tilebar's dock geometry, tile widths, overflow clamping, and per-display positioning.
public enum DockLayoutMath {
    public static let tileGap: CGFloat = 8
    public static let dockPadding: CGFloat = 8
    public static let separatorWidth: CGFloat = 10 // 1 px visual line + horizontal breathing room
    public static let screenHorizontalMargin: CGFloat = 20 // 40 pt total horizontal clearance
    public static let edgeOffset: CGFloat = 8

    /// Computes tile width in points for a given tile size and height preset (`unit = tileHeight`).
    /// `1x = unit`, `2x = 2*unit + gap`, `3x = 3*unit + 2*gap`.
    public static func tileWidth(for size: TileSize, tileHeight: CGFloat, gap: CGFloat = tileGap) -> CGFloat {
        let u = CGFloat(size.units)
        return u * tileHeight + max(0, u - 1) * gap
    }

    /// Computes intrinsic horizontal content width (excluding outer dock padding) for a list of widgets.
    public static func contentWidth(
        for widgets: [WidgetInstance],
        tileHeight: CGFloat,
        includeAddButton: Bool = false,
        gap: CGFloat = tileGap
    ) -> CGFloat {
        var total: CGFloat = 0
        let count = widgets.count + (includeAddButton ? 1 : 0)
        guard count > 0 else { return tileHeight }

        for (index, widget) in widgets.enumerated() {
            if widget.isSeparator {
                total += separatorWidth
            } else {
                total += tileWidth(for: widget.size, tileHeight: tileHeight, gap: gap)
            }
            if index < count - 1 {
                total += gap
            }
        }
        if includeAddButton {
            total += tileHeight
        }
        return total
    }

    public struct DockMetrics: Equatable, Sendable {
        public let contentWidth: CGFloat
        public let visibleDockWidth: CGFloat
        public let dockHeight: CGFloat
        public let overflowsHorizontally: Bool
    }

    /// Computes dock dimensions capped at `displayWidth - 40 pt` when overflowing.
    public static func dockMetrics(
        for widgets: [WidgetInstance],
        tileHeight: CGFloat,
        displayWidth: CGFloat,
        includeAddButton: Bool = false
    ) -> DockMetrics {
        let inner = contentWidth(for: widgets, tileHeight: tileHeight, includeAddButton: includeAddButton)
        let idealTotal = inner + dockPadding * 2
        let maxAllowed = max(tileHeight + dockPadding * 2, displayWidth - (screenHorizontalMargin * 2))
        let overflows = idealTotal > maxAllowed
        let clampedWidth = min(idealTotal, maxAllowed)
        let height = tileHeight + dockPadding * 2
        return DockMetrics(
            contentWidth: inner,
            visibleDockWidth: clampedWidth,
            dockHeight: height,
            overflowsHorizontally: overflows
        )
    }

    public static let dotPanelSize = CGSize(width: 64, height: 30)

    /// Detects where the macOS system Dock currently sits based on `screenFrame` vs `visibleFrame`.
    public static func detectSystemDockEdge(screenFrame: CGRect, visibleFrame: CGRect) -> SystemDockEdge {
        if visibleFrame.minX - screenFrame.minX > 4 { return .left }
        if screenFrame.maxX - visibleFrame.maxX > 4 { return .right }
        if visibleFrame.minY - screenFrame.minY > 4 { return .bottom }
        return .hidden
    }

    /// Computes horizontal origin inside `visibleFrame` for Left / Center / Right alignment.
    private static func alignedX(
        width: CGFloat,
        alignment: DockHorizontalAlignment,
        visibleFrame: CGRect,
        margin: CGFloat
    ) -> CGFloat {
        let minX = visibleFrame.minX + margin
        let maxX = max(minX, visibleFrame.maxX - width - margin)
        let rawX: CGFloat
        switch alignment {
        case .left:
            rawX = minX
        case .center:
            rawX = round(visibleFrame.midX - width / 2)
        case .right:
            rawX = maxX
        }
        return clamp(rawX, min: minX, max: maxX)
    }

    /// Computes the collapsed hover-dot panel frame at the chosen edge and horizontal alignment.
    public static func collapsedDotFrame(
        position: DockPosition,
        alignment: DockHorizontalAlignment = .center,
        screenFrame: CGRect,
        visibleFrame: CGRect,
        savedFloatingOrigin: CGPoint? = nil
    ) -> CGRect {
        let size = dotPanelSize
        let systemDock = detectSystemDockEdge(screenFrame: screenFrame, visibleFrame: visibleFrame)

        switch position {
        case .bottom:
            let y: CGFloat = systemDock == .bottom ? (visibleFrame.minY + 4) : (screenFrame.minY + 4)
            let x = alignedX(width: size.width, alignment: alignment, visibleFrame: visibleFrame, margin: screenHorizontalMargin)
            return CGRect(x: round(x), y: round(y), width: size.width, height: size.height)

        case .top:
            let y = visibleFrame.maxY - size.height - 4
            let x = alignedX(width: size.width, alignment: alignment, visibleFrame: visibleFrame, margin: screenHorizontalMargin)
            return CGRect(x: round(x), y: round(y), width: size.width, height: size.height)

        case .floating:
            let raw = savedFloatingOrigin ?? CGPoint(
                x: alignedX(width: size.width, alignment: alignment, visibleFrame: visibleFrame, margin: screenHorizontalMargin),
                y: visibleFrame.minY + 110
            )
            let x = clamp(raw.x, min: visibleFrame.minX + 8, max: max(visibleFrame.minX + 8, visibleFrame.maxX - size.width - 8))
            let y = clamp(raw.y, min: visibleFrame.minY + 8, max: max(visibleFrame.minY + 8, visibleFrame.maxY - size.height - 8))
            return CGRect(x: round(x), y: round(y), width: size.width, height: size.height)
        }
    }

    /// Computes the dock panel origin on a display given Cocoa screen coordinates (`frame` and `visibleFrame`).
    /// - Bottom: respects Left / Center / Right alignment; sits cleanly at bottom edge when macOS Dock is Left/Right/Hidden,
    ///   or directly above the macOS Dock if the macOS Dock is at the bottom.
    /// - Top: sits below the menu bar at the chosen horizontal alignment.
    /// - Floating: restores saved per-display origin clamped inside `visibleFrame`.
    public static func dockFrame(
        position: DockPosition,
        alignment: DockHorizontalAlignment = .center,
        dockSize: CGSize,
        screenFrame: CGRect,
        visibleFrame: CGRect,
        savedFloatingOrigin: CGPoint? = nil,
        isAutoHiddenOffscreen: Bool = false
    ) -> CGRect {
        let systemDock = detectSystemDockEdge(screenFrame: screenFrame, visibleFrame: visibleFrame)

        switch position {
        case .bottom:
            let baseY: CGFloat
            if isAutoHiddenOffscreen {
                baseY = screenFrame.minY - dockSize.height + 2
            } else if systemDock == .bottom {
                // Sit cleanly above the visible bottom system Dock
                baseY = visibleFrame.minY + edgeOffset
            } else {
                // System Dock is Left, Right, or auto-hidden; bottom edge is free
                baseY = screenFrame.minY + edgeOffset
            }
            let x = alignedX(width: dockSize.width, alignment: alignment, visibleFrame: visibleFrame, margin: screenHorizontalMargin)
            return CGRect(x: round(x), y: round(baseY), width: dockSize.width, height: dockSize.height)

        case .top:
            let baseY: CGFloat
            if isAutoHiddenOffscreen {
                baseY = visibleFrame.maxY - 2
            } else {
                baseY = visibleFrame.maxY - dockSize.height - edgeOffset
            }
            let x = alignedX(width: dockSize.width, alignment: alignment, visibleFrame: visibleFrame, margin: screenHorizontalMargin)
            return CGRect(x: round(x), y: round(baseY), width: dockSize.width, height: dockSize.height)

        case .floating:
            let raw = savedFloatingOrigin ?? CGPoint(
                x: alignedX(width: dockSize.width, alignment: alignment, visibleFrame: visibleFrame, margin: screenHorizontalMargin),
                y: visibleFrame.minY + 110
            )
            let clampedX = clamp(raw.x, min: visibleFrame.minX + 8, max: max(visibleFrame.minX + 8, visibleFrame.maxX - dockSize.width - 8))
            let clampedY = clamp(raw.y, min: visibleFrame.minY + 8, max: max(visibleFrame.minY + 8, visibleFrame.maxY - dockSize.height - 8))
            return CGRect(x: round(clampedX), y: round(clampedY), width: dockSize.width, height: dockSize.height)
        }
    }

    private static func clamp(_ value: CGFloat, min lower: CGFloat, max upper: CGFloat) -> CGFloat {
        if upper < lower { return lower }
        return Swift.min(Swift.max(value, lower), upper)
    }
}
