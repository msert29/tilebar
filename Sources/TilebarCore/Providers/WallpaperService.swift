import Foundation
import AppKit
import CoreGraphics

public enum WallpaperCategory: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case all = "All"
    case cars = "Cars"
    case cozy = "Cozy"
    case dark = "Dark"
    case gradient = "Gradient"
    case landscape = "Landscape"
    case nature = "Nature"
    case new = "New"

    public var id: String { rawValue }
}

public struct WallpaperItem: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let category: WallpaperCategory
    public let fileURL: URL
    public let isBundled: Bool
}

/// Manages 42+ bundled wallpapers and custom user folders, applies wallpapers via `NSWorkspace.setDesktopImageURL`,
/// and samples average wallpaper luminance under the dock frame to auto-step dark glass tint for WCAG AA contrast.
@MainActor
public final class WallpaperService: ObservableObject {
    @Published public private(set) var wallpapers: [WallpaperItem] = []
    @Published public var selectedWallpaperID: String?

    private let cacheDirectory: URL

    public init() {
        let base = ProfileStore.defaultBaseDirectory.appendingPathComponent("Wallpapers", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        self.cacheDirectory = base
        reloadWallpapers(customFolders: [])
    }

    public func reloadWallpapers(customFolders: [String]) {
        var items: [WallpaperItem] = []

        // 1. Load bundled wallpapers from app Resources/Wallpapers if present, or synthesize high-res local collection on first run
        let bundleWallpapersDir = Bundle.main.resourceURL?.appendingPathComponent("Wallpapers", isDirectory: true)
        let sourceDir: URL
        if let bundleDir = bundleWallpapersDir,
           FileManager.default.fileExists(atPath: bundleDir.path),
           let files = try? FileManager.default.contentsOfDirectory(atPath: bundleDir.path),
           files.count >= 40 {
            sourceDir = bundleDir
        } else {
            ensureGeneratedWallpapersExist()
            sourceDir = cacheDirectory
        }

        for spec in Self.bundledCatalogSpecs {
            let url = sourceDir.appendingPathComponent("\(spec.id).png")
            if FileManager.default.fileExists(atPath: url.path) {
                items.append(WallpaperItem(id: spec.id, name: spec.name, category: spec.category, fileURL: url, isBundled: true))
            }
        }

        // 2. Append user-added folders
        let imageExts: Set<String> = ["png", "jpg", "jpeg", "heic", "webp"]
        for folderPath in customFolders {
            let folderURL = URL(fileURLWithPath: folderPath)
            guard let files = try? FileManager.default.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
                continue
            }
            for file in files where imageExts.contains(file.pathExtension.lowercased()) {
                items.append(WallpaperItem(
                    id: "custom-\(file.path)",
                    name: file.deletingPathExtension().lastPathComponent,
                    category: .new,
                    fileURL: file,
                    isBundled: false
                ))
            }
        }

        self.wallpapers = items
    }

    public func applyWallpaper(_ item: WallpaperItem, to screens: [NSScreen]? = nil) {
        let targets = screens ?? NSScreen.screens
        for screen in targets {
            try? NSWorkspace.shared.setDesktopImageURL(item.fileURL, for: screen, options: [:])
        }
        selectedWallpaperID = item.id
    }

    public func applyWallpaperByID(_ id: String?) {
        guard let id, let item = wallpapers.first(where: { $0.id == id }) else { return }
        applyWallpaper(item)
    }

    /// Samples the average perceived luminance (0.0 dark ... 1.0 bright) and average RGB color of the desktop image
    /// for a given screen, so the dock can increase dark glass tint over bright wallpapers and support "Tinted" style.
    public static func sampleDesktopAppearance(for screen: NSScreen) -> (luminance: Double, rgb: (r: Double, g: Double, b: Double)) {
        guard let url = NSWorkspace.shared.desktopImageURL(for: screen),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return (0.3, (0.12, 0.14, 0.18))
        }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 32
        ]
        guard let cgImg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else {
            return (0.3, (0.12, 0.14, 0.18))
        }

        let w = cgImg.width
        let h = cgImg.height
        guard w > 0, h > 0 else { return (0.3, (0.12, 0.14, 0.18)) }

        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return (0.3, (0.12, 0.14, 0.18))
        }
        ctx.draw(cgImg, in: CGRect(x: 0, y: 0, width: w, height: h))

        var rSum: Double = 0
        var gSum: Double = 0
        var bSum: Double = 0
        let total = Double(w * h)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            rSum += Double(pixels[i]) / 255.0
            gSum += Double(pixels[i + 1]) / 255.0
            bSum += Double(pixels[i + 2]) / 255.0
        }
        let r = rSum / total
        let g = gSum / total
        let b = bSum / total
        let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return (lum, (r, g, b))
    }

    // MARK: - 42 Bundled Wallpapers Catalog (6 per each of 7 themed categories)

    public struct BundledSpec: Sendable {
        public let id: String
        public let name: String
        public let category: WallpaperCategory
        public let c1: (CGFloat, CGFloat, CGFloat)
        public let c2: (CGFloat, CGFloat, CGFloat)
        public let accent: (CGFloat, CGFloat, CGFloat)
        public let style: Int
    }

    public static let bundledCatalogSpecs: [BundledSpec] = [
        // Gradient (6)
        BundledSpec(id: "gradient-01", name: "Midnight Aurora", category: .gradient, c1: (0.05, 0.08, 0.20), c2: (0.12, 0.34, 0.56), accent: (0.35, 0.78, 0.98), style: 0),
        BundledSpec(id: "gradient-02", name: "Solar Dusk", category: .gradient, c1: (0.18, 0.06, 0.24), c2: (0.64, 0.22, 0.32), accent: (0.98, 0.62, 0.20), style: 0),
        BundledSpec(id: "gradient-03", name: "Emerald Mist", category: .gradient, c1: (0.04, 0.14, 0.14), c2: (0.10, 0.42, 0.34), accent: (0.20, 0.78, 0.55), style: 1),
        BundledSpec(id: "gradient-04", name: "Ultraviolet Bloom", category: .gradient, c1: (0.09, 0.05, 0.18), c2: (0.34, 0.16, 0.58), accent: (0.75, 0.35, 0.95), style: 1),
        BundledSpec(id: "gradient-05", name: "Glacier Dawn", category: .gradient, c1: (0.74, 0.84, 0.94), c2: (0.92, 0.94, 0.98), accent: (0.38, 0.64, 0.94), style: 0),
        BundledSpec(id: "gradient-06", name: "Copper Silk", category: .gradient, c1: (0.16, 0.09, 0.07), c2: (0.48, 0.24, 0.14), accent: (0.90, 0.54, 0.28), style: 1),

        // Dark (6)
        BundledSpec(id: "dark-01", name: "Obsidian Waves", category: .dark, c1: (0.03, 0.03, 0.05), c2: (0.11, 0.12, 0.16), accent: (0.24, 0.46, 0.88), style: 2),
        BundledSpec(id: "dark-02", name: "Carbon Mesh", category: .dark, c1: (0.05, 0.05, 0.06), c2: (0.14, 0.14, 0.16), accent: (0.45, 0.45, 0.50), style: 2),
        BundledSpec(id: "dark-03", name: "Noir Indigo", category: .dark, c1: (0.04, 0.04, 0.10), c2: (0.10, 0.12, 0.26), accent: (0.38, 0.34, 0.90), style: 1),
        BundledSpec(id: "dark-04", name: "Deep Graphite", category: .dark, c1: (0.06, 0.07, 0.08), c2: (0.16, 0.18, 0.20), accent: (0.20, 0.78, 0.35), style: 2),
        BundledSpec(id: "dark-05", name: "Eclipse Ring", category: .dark, c1: (0.02, 0.02, 0.03), c2: (0.10, 0.07, 0.14), accent: (0.96, 0.48, 0.12), style: 1),
        BundledSpec(id: "dark-06", name: "Slate Horizon", category: .dark, c1: (0.07, 0.08, 0.11), c2: (0.15, 0.18, 0.24), accent: (0.36, 0.72, 0.95), style: 0),

        // Landscape (6)
        BundledSpec(id: "landscape-01", name: "Sierra Ridge", category: .landscape, c1: (0.08, 0.14, 0.26), c2: (0.38, 0.30, 0.46), accent: (0.94, 0.56, 0.36), style: 3),
        BundledSpec(id: "landscape-02", name: "Fjord Twilight", category: .landscape, c1: (0.05, 0.12, 0.18), c2: (0.18, 0.34, 0.42), accent: (0.58, 0.80, 0.88), style: 3),
        BundledSpec(id: "landscape-03", name: "Mojave Dunes", category: .landscape, c1: (0.32, 0.18, 0.14), c2: (0.76, 0.44, 0.26), accent: (0.96, 0.76, 0.48), style: 3),
        BundledSpec(id: "landscape-04", name: "Alpine Mist", category: .landscape, c1: (0.16, 0.22, 0.30), c2: (0.48, 0.56, 0.66), accent: (0.86, 0.90, 0.94), style: 3),
        BundledSpec(id: "landscape-05", name: "Kyoto Dusk", category: .landscape, c1: (0.14, 0.08, 0.18), c2: (0.44, 0.20, 0.32), accent: (0.92, 0.46, 0.48), style: 3),
        BundledSpec(id: "landscape-06", name: "Nordic Coast", category: .landscape, c1: (0.07, 0.16, 0.22), c2: (0.20, 0.38, 0.44), accent: (0.72, 0.86, 0.88), style: 3),

        // Nature (6)
        BundledSpec(id: "nature-01", name: "Redwood Canopy", category: .nature, c1: (0.05, 0.14, 0.08), c2: (0.16, 0.34, 0.18), accent: (0.48, 0.72, 0.38), style: 3),
        BundledSpec(id: "nature-02", name: "Ocean Kelp", category: .nature, c1: (0.04, 0.16, 0.20), c2: (0.08, 0.38, 0.42), accent: (0.24, 0.76, 0.72), style: 1),
        BundledSpec(id: "nature-03", name: "Mossy Brook", category: .nature, c1: (0.08, 0.18, 0.12), c2: (0.24, 0.44, 0.28), accent: (0.64, 0.82, 0.50), style: 0),
        BundledSpec(id: "nature-04", name: "Autumn Birch", category: .nature, c1: (0.26, 0.14, 0.06), c2: (0.62, 0.36, 0.12), accent: (0.94, 0.72, 0.24), style: 3),
        BundledSpec(id: "nature-05", name: "Meadow Morning", category: .nature, c1: (0.58, 0.74, 0.62), c2: (0.86, 0.92, 0.84), accent: (0.34, 0.62, 0.42), style: 0),
        BundledSpec(id: "nature-06", name: "Lagoon Coral", category: .nature, c1: (0.06, 0.24, 0.32), c2: (0.18, 0.56, 0.64), accent: (0.96, 0.54, 0.44), style: 1),

        // Cozy (6)
        BundledSpec(id: "cozy-01", name: "Warm Study", category: .cozy, c1: (0.18, 0.12, 0.09), c2: (0.38, 0.26, 0.18), accent: (0.92, 0.68, 0.38), style: 1),
        BundledSpec(id: "cozy-02", name: "Espresso Roast", category: .cozy, c1: (0.12, 0.08, 0.06), c2: (0.28, 0.18, 0.14), accent: (0.76, 0.54, 0.36), style: 0),
        BundledSpec(id: "cozy-03", name: "Rainy Cabin", category: .cozy, c1: (0.10, 0.14, 0.16), c2: (0.24, 0.30, 0.32), accent: (0.88, 0.62, 0.32), style: 2),
        BundledSpec(id: "cozy-04", name: "Amber Hearth", category: .cozy, c1: (0.22, 0.10, 0.06), c2: (0.54, 0.26, 0.12), accent: (0.98, 0.74, 0.30), style: 1),
        BundledSpec(id: "cozy-05", name: "Matcha Ceramic", category: .cozy, c1: (0.18, 0.24, 0.16), c2: (0.40, 0.48, 0.34), accent: (0.78, 0.84, 0.70), style: 0),
        BundledSpec(id: "cozy-06", name: "Linen Sunlight", category: .cozy, c1: (0.84, 0.80, 0.74), c2: (0.94, 0.90, 0.84), accent: (0.76, 0.58, 0.42), style: 1),

        // Cars (6)
        BundledSpec(id: "cars-01", name: "Midnight GT", category: .cars, c1: (0.04, 0.06, 0.12), c2: (0.14, 0.18, 0.28), accent: (0.96, 0.24, 0.22), style: 2),
        BundledSpec(id: "cars-02", name: "Apex Crimson", category: .cars, c1: (0.14, 0.03, 0.05), c2: (0.48, 0.08, 0.12), accent: (0.98, 0.36, 0.24), style: 2),
        BundledSpec(id: "cars-03", name: "Autobahn Silver", category: .cars, c1: (0.12, 0.14, 0.16), c2: (0.36, 0.40, 0.44), accent: (0.18, 0.64, 0.98), style: 2),
        BundledSpec(id: "cars-04", name: "Le Mans Blue", category: .cars, c1: (0.04, 0.10, 0.28), c2: (0.12, 0.30, 0.66), accent: (0.96, 0.68, 0.14), style: 2),
        BundledSpec(id: "cars-05", name: "Racing Green", category: .cars, c1: (0.03, 0.12, 0.08), c2: (0.08, 0.30, 0.20), accent: (0.86, 0.72, 0.32), style: 2),
        BundledSpec(id: "cars-06", name: "Turbo Neon", category: .cars, c1: (0.08, 0.04, 0.14), c2: (0.24, 0.08, 0.38), accent: (0.18, 0.88, 0.96), style: 2),

        // New (6)
        BundledSpec(id: "new-01", name: "Prism Pulse", category: .new, c1: (0.06, 0.12, 0.26), c2: (0.40, 0.18, 0.56), accent: (0.24, 0.88, 0.76), style: 1),
        BundledSpec(id: "new-02", name: "Titanium Studio", category: .new, c1: (0.14, 0.14, 0.15), c2: (0.30, 0.30, 0.32), accent: (0.72, 0.74, 0.78), style: 0),
        BundledSpec(id: "new-03", name: "Cobalt Glass", category: .new, c1: (0.04, 0.12, 0.32), c2: (0.10, 0.44, 0.88), accent: (0.58, 0.86, 1.00), style: 1),
        BundledSpec(id: "new-04", name: "Coral Horizon", category: .new, c1: (0.22, 0.08, 0.16), c2: (0.78, 0.32, 0.38), accent: (0.98, 0.74, 0.42), style: 3),
        BundledSpec(id: "new-05", name: "Mint Vapor", category: .new, c1: (0.06, 0.20, 0.20), c2: (0.16, 0.56, 0.50), accent: (0.64, 0.96, 0.82), style: 1),
        BundledSpec(id: "new-06", name: "Monolith Gold", category: .new, c1: (0.07, 0.06, 0.05), c2: (0.20, 0.16, 0.10), accent: (0.94, 0.74, 0.28), style: 2)
    ]

    private func ensureGeneratedWallpapersExist() {
        for spec in Self.bundledCatalogSpecs {
            let dest = cacheDirectory.appendingPathComponent("\(spec.id).png")
            if !FileManager.default.fileExists(atPath: dest.path) {
                Self.renderWallpaper(spec: spec, to: dest, width: 1280, height: 800)
            }
        }
    }

    public static func renderWallpaper(spec: BundledSpec, to url: URL, width: Int, height: Int) {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }

        let w = CGFloat(width)
        let h = CGFloat(height)

        // Base gradient
        let colors = [
            CGColor(colorSpace: cs, components: [spec.c1.0, spec.c1.1, spec.c1.2, 1.0])!,
            CGColor(colorSpace: cs, components: [spec.c2.0, spec.c2.1, spec.c2.2, 1.0])!
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: w, y: h), options: [])
        }

        // Styled geometric / landscape / ambient light layer
        let glowColors = [
            CGColor(colorSpace: cs, components: [spec.accent.0, spec.accent.1, spec.accent.2, 0.55])!,
            CGColor(colorSpace: cs, components: [spec.accent.0, spec.accent.1, spec.accent.2, 0.0])!
        ] as CFArray
        if let rad = CGGradient(colorsSpace: cs, colors: glowColors, locations: [0, 1]) {
            switch spec.style {
            case 1:
                ctx.drawRadialGradient(rad, startCenter: CGPoint(x: w * 0.72, y: h * 0.68), startRadius: 10, endCenter: CGPoint(x: w * 0.72, y: h * 0.68), endRadius: w * 0.45, options: [])
                ctx.drawRadialGradient(rad, startCenter: CGPoint(x: w * 0.25, y: h * 0.30), startRadius: 10, endCenter: CGPoint(x: w * 0.25, y: h * 0.30), endRadius: w * 0.38, options: [])
            case 2:
                // Sleek diagonal speed lines / architectural bands
                ctx.saveGState()
                ctx.setFillColor(red: spec.accent.0, green: spec.accent.1, blue: spec.accent.2, alpha: 0.16)
                for i in 0..<5 {
                    let offset = CGFloat(i) * w * 0.22
                    ctx.beginPath()
                    ctx.move(to: CGPoint(x: offset - 140, y: 0))
                    ctx.addLine(to: CGPoint(x: offset + 40, y: 0))
                    ctx.addLine(to: CGPoint(x: offset + 320, y: h))
                    ctx.addLine(to: CGPoint(x: offset + 140, y: h))
                    ctx.closePath()
                    ctx.fillPath()
                }
                ctx.restoreGState()
            case 3:
                // Layered mountain / horizon silhouettes
                ctx.drawRadialGradient(rad, startCenter: CGPoint(x: w * 0.5, y: h * 0.62), startRadius: 20, endCenter: CGPoint(x: w * 0.5, y: h * 0.62), endRadius: w * 0.55, options: [])
                let ridgeColors: [(CGFloat, CGFloat)] = [(0.45, 0.28), (0.32, 0.45), (0.20, 0.68)]
                for (idx, pair) in ridgeColors.enumerated() {
                    let base = h * pair.0
                    ctx.setFillColor(red: spec.c1.0 * 0.7, green: spec.c1.1 * 0.7, blue: spec.c1.2 * 0.7, alpha: pair.1)
                    ctx.beginPath()
                    ctx.move(to: CGPoint(x: 0, y: 0))
                    ctx.addLine(to: CGPoint(x: 0, y: base))
                    ctx.addCurve(
                        to: CGPoint(x: w * 0.5, y: base + CGFloat(idx + 1) * 44),
                        control1: CGPoint(x: w * 0.2, y: base + 80),
                        control2: CGPoint(x: w * 0.35, y: base - 30)
                    )
                    ctx.addCurve(
                        to: CGPoint(x: w, y: base - 20),
                        control1: CGPoint(x: w * 0.7, y: base + 90),
                        control2: CGPoint(x: w * 0.86, y: base + 10)
                    )
                    ctx.addLine(to: CGPoint(x: w, y: 0))
                    ctx.closePath()
                    ctx.fillPath()
                }
            default:
                ctx.drawRadialGradient(rad, startCenter: CGPoint(x: w * 0.5, y: h * 0.55), startRadius: 10, endCenter: CGPoint(x: w * 0.5, y: h * 0.55), endRadius: w * 0.52, options: [])
            }
        }

        if let img = ctx.makeImage(),
           let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            CGImageDestinationFinalize(dest)
        }
    }
}
