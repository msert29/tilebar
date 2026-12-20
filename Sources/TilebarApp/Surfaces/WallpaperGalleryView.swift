import SwiftUI
import AppKit
import ImageIO
import TilebarCore

/// Wallpaper Gallery (§6.6): glass panel with category chips, 5-column 16:10 lazy thumbnails,
/// blue ring + ✓ badge on selected wallpaper, "Add folder…" picker, and per-profile wallpaper memory.
public struct WallpaperGalleryView: View {
    @ObservedObject public var coordinator: TilebarCoordinator
    @State private var selectedCategory: WallpaperCategory = .all

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)

    public var body: some View {
        let theme = coordinator.currentTheme()
        let filtered = coordinator.wallpapers.wallpapers.filter { item in
            selectedCategory == .all || item.category == selectedCategory
        }

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Wallpapers")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                Text("\(filtered.count)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.white.opacity(0.14)))

                Spacer()

                Button(action: pickCustomFolder) {
                    Label("Add folder…", systemImage: "folder.badge.plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                }
                .buttonStyle(.plain)

                Button(action: { coordinator.panelManager.closeWallpaperGallery() }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }

            // Category chips (All, Cars, Cozy, Dark, Gradient, Landscape, Nature, New; selected = blue)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(WallpaperCategory.allCases) { cat in
                        let selected = selectedCategory == cat
                        Button(action: { selectedCategory = cat }) {
                            Text(cat.rawValue)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(height: 28)
                                .background(Capsule().fill(selected ? TilebarTheme.activeBlue : Color.white.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // 5-column grid of 16:10 thumbnails (10 pt radius)
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(filtered) { item in
                        let isSelected = coordinator.activeProfile.wallpaperID == item.id ||
                            coordinator.wallpapers.selectedWallpaperID == item.id
                        WallpaperThumbTile(item: item, isSelected: isSelected) {
                            coordinator.applyWallpaper(item)
                        }
                    }
                }
                .padding(2)
            }
        }
        .padding(20)
        .frame(width: 820, height: 520)
        .background(DockGlassBackdrop(theme: theme, cornerRadius: theme.panelRadius))
        .clipShape(RoundedRectangle(cornerRadius: theme.panelRadius, style: .continuous))
    }

    private func pickCustomFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            coordinator.addCustomWallpaperFolder(url.path)
        }
    }
}

private struct WallpaperThumbTile: View {
    let item: WallpaperItem
    let isSelected: Bool
    let onTap: () -> Void

    @State private var image: NSImage?
    private static let cache = NSCache<NSString, NSImage>()

    var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let image {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Color.white.opacity(0.08)
                    }
                }
                .aspectRatio(16.0 / 10.0, contentMode: .fill)
                .clipped()

                LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)

                Text(item.name)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(6)

                if isSelected {
                    VStack {
                        HStack {
                            Spacer()
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(.white, TilebarTheme.activeBlue)
                                .padding(6)
                        }
                        Spacer()
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected ? TilebarTheme.activeBlue : Color.white.opacity(0.12), lineWidth: isSelected ? 2 : 0.75)
            )
        }
        .buttonStyle(.plain)
        .onAppear(perform: loadThumb)
    }

    private func loadThumb() {
        let key = item.fileURL.path as NSString
        if let cached = Self.cache.object(forKey: key) {
            self.image = cached
            return
        }
        let url = item.fileURL
        DispatchQueue.global(qos: .userInitiated).async {
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return }
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 320
            ]
            if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
                let ns = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                Self.cache.setObject(ns, forKey: key)
                DispatchQueue.main.async { self.image = ns }
            }
        }
    }
}
