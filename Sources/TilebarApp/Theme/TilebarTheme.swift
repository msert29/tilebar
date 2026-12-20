import SwiftUI
import AppKit
import TilebarCore

/// Visual design system implementing Section 3 of the Tilebar specification.
/// Dark glass on any wallpaper with adaptive tint stepping for bright wallpapers,
/// Reduce Transparency fallback to solid `#1C1C1E`, and WCAG AA contrast.
@MainActor
public struct TilebarTheme {
    public let preferences: TilebarPreferences
    public let reduceTransparency: Bool
    public let reduceMotion: Bool
    public let desktopLuminance: Double
    public let wallpaperTintRGB: (r: Double, g: Double, b: Double)

    public init(
        preferences: TilebarPreferences,
        reduceTransparency: Bool = false,
        reduceMotion: Bool = false,
        desktopLuminance: Double = 0.3,
        wallpaperTintRGB: (r: Double, g: Double, b: Double) = (0.12, 0.14, 0.18)
    ) {
        self.preferences = preferences
        self.reduceTransparency = reduceTransparency
        self.reduceMotion = reduceMotion
        self.desktopLuminance = desktopLuminance
        self.wallpaperTintRGB = wallpaperTintRGB
    }

    public var dockRadius: CGFloat { preferences.cornerStyle.dockRadius }
    public var tileRadius: CGFloat { preferences.cornerStyle.tileRadius }
    public var tileHeight: CGFloat { preferences.tileSizePreset.tileHeight }
    public var panelRadius: CGFloat { 24 }
    public var tileGap: CGFloat { DockLayoutMath.tileGap }
    public var dockPadding: CGFloat { DockLayoutMath.dockPadding }

    /// Increases black tint over bright wallpapers so secondary text always passes WCAG AA (>= 4.5:1).
    public var adaptiveGlassTintOpacity: Double {
        if desktopLuminance > 0.65 { return 0.56 }
        if desktopLuminance > 0.48 { return 0.45 }
        return 0.35
    }

    public var tileBG: Color {
        preferences.showTileBackgrounds ? Color.white.opacity(0.06) : Color.clear
    }

    public var tileHoverBG: Color {
        Color.white.opacity(0.09) // #FFFFFF17
    }

    public var tilePressedBG: Color {
        Color.white.opacity(0.04) // #FFFFFF0A
    }

    public var innerStroke: Color {
        Color.white.opacity(0.10) // #FFFFFF1A
    }

    public var textPrimary: Color { .white }

    /// WCAG AA compliant secondary label on dark glass and solid `#1C1C1E`.
    public var textSecondary: Color {
        Color.white.opacity(0.68)
    }

    public var accentColor: Color {
        switch preferences.accentPreset {
        case .oceanBlue: return Color(red: 0x0A / 255.0, green: 0x84 / 255.0, blue: 1.0)
        case .ultraviolet: return Color(red: 0xBF / 255.0, green: 0x5A / 255.0, blue: 0xF2 / 255.0)
        case .solarAmber: return Color(red: 1.0, green: 0x9F / 255.0, blue: 0x0A / 255.0)
        }
    }

    // Semantic state colors (§3)
    public static let positiveGreen = Color(red: 0x34 / 255.0, green: 0xC7 / 255.0, blue: 0x59 / 255.0)
    public static let alertRed = Color(red: 1.0, green: 0x45 / 255.0, blue: 0x3A / 255.0)
    public static let activeBlue = Color(red: 0x0A / 255.0, green: 0x84 / 255.0, blue: 1.0)
    public static let darkModePurple = Color(red: 0xBF / 255.0, green: 0x5A / 255.0, blue: 0xF2 / 255.0)
    public static let focusOrange = Color(red: 1.0, green: 0x9F / 255.0, blue: 0x0A / 255.0)
    public static let hydrationCyan = Color(red: 0x5A / 255.0, green: 0xC8 / 255.0, blue: 0xFA / 255.0)
    public static let ringTrack = Color.white.opacity(0.12) // #FFFFFF1F
    public static let solidFallbackBG = Color(red: 0x1C / 255.0, green: 0x1C / 255.0, blue: 0x1E / 255.0)

    public var springAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.14) : .spring(response: 0.35, dampingFraction: 0.82)
    }

    public func bigValueFont(compactScale: CGFloat = 1.0) -> Font {
        let base: CGFloat = preferences.tileSizePreset == .compact ? 22 : (preferences.tileSizePreset == .large ? 34 : 28)
        return .system(size: base * compactScale, weight: .semibold, design: .rounded)
    }

    public var labelFont: Font {
        .system(size: 11, weight: .medium)
    }

    public func monoFont(_ size: CGFloat = 13, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

/// Native NSVisualEffectView glass backdrop (.hudWindow, .behindWindow) with Reduce Transparency fallback.
public struct DockGlassBackdrop: View {
    public let theme: TilebarTheme
    public let cornerRadius: CGFloat

    public init(theme: TilebarTheme, cornerRadius: CGFloat) {
        self.theme = theme
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        ZStack {
            if theme.reduceTransparency || theme.preferences.dockStyle == .solid {
                TilebarTheme.solidFallbackBG
            } else {
                VisualEffectGlassView(material: .hudWindow, blendingMode: .behindWindow)
                if theme.preferences.dockStyle == .tinted {
                    Color(
                        red: theme.wallpaperTintRGB.r * 0.45,
                        green: theme.wallpaperTintRGB.g * 0.45,
                        blue: theme.wallpaperTintRGB.b * 0.45,
                        opacity: max(0.50, theme.adaptiveGlassTintOpacity)
                    )
                } else {
                    Color.black.opacity(theme.adaptiveGlassTintOpacity)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(theme.innerStroke, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.40), radius: 15, x: 0, y: 10)
    }
}

public struct VisualEffectGlassView: NSViewRepresentable {
    public let material: NSVisualEffectView.Material
    public let blendingMode: NSVisualEffectView.BlendingMode

    public init(material: NSVisualEffectView.Material = .hudWindow, blendingMode: NSVisualEffectView.BlendingMode = .behindWindow) {
        self.material = material
        self.blendingMode = blendingMode
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

/// Reusable circular progress ring (4 pt stroke, round caps, `#FFFFFF1F` track).
public struct TileProgressRing: View {
    public let progress: Double
    public let color: Color
    public var lineWidth: CGFloat = 4

    public var body: some View {
        ZStack {
            Circle()
                .stroke(TilebarTheme.ringTrack, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

/// Reusable sparkline area chart for CPU, RAM, Network, and Stocks widgets.
public struct SparklineAreaChart: View {
    public let values: [Double]
    public let color: Color

    public var body: some View {
        GeometryReader { geo in
            let pts = normalizedPoints(in: geo.size)
            if pts.count >= 2 {
                ZStack {
                    Path { p in
                        p.move(to: CGPoint(x: pts[0].x, y: geo.size.height))
                        for pt in pts { p.addLine(to: pt) }
                        p.addLine(to: CGPoint(x: pts.last!.x, y: geo.size.height))
                        p.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            colors: [color.opacity(0.40), color.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    Path { p in
                        p.move(to: pts[0])
                        for pt in pts.dropFirst() { p.addLine(to: pt) }
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }

    private func normalizedPoints(in size: CGSize) -> [CGPoint] {
        guard values.count >= 2 else { return [] }
        let minV = values.min() ?? 0
        let maxV = max(minV + 0.001, values.max() ?? 1)
        let stepX = size.width / CGFloat(values.count - 1)
        return values.enumerated().map { idx, val in
            let norm = (val - minV) / (maxV - minV)
            return CGPoint(x: CGFloat(idx) * stepX, y: size.height * (1 - CGFloat(norm)))
        }
    }
}
