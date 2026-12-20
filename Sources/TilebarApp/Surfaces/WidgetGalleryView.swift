import SwiftUI
import TilebarCore

/// Widget Gallery (§6.4): 940×560 glass panel rising from the dock with 20-category sidebar,
/// instant search, and live real-size tile previews that can be clicked or dragged directly into the dock.
public struct WidgetGalleryView: View {
    @ObservedObject public var coordinator: TilebarCoordinator

    @State private var selectedCategory: WidgetCategory = .all
    @State private var searchQuery: String = ""

    public var body: some View {
        let theme = coordinator.currentTheme()
        let matches = WidgetCatalogRegistry.filtered(category: selectedCategory, searchQuery: searchQuery)
        let grouped = groupByCategory(matches)

        VStack(spacing: 0) {
            // Header: "All Widgets" + count capsule, search field, ✕
            HStack(spacing: 12) {
                Text(selectedCategory.rawValue)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)

                Text("\(matches.count)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.white.opacity(0.14)))

                Spacer()

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                    TextField("Search widgets", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundStyle(.white)
                    if !searchQuery.isEmpty {
                        Button(action: { searchQuery = "" }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(theme.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .frame(width: 240, height: 32)
                .background(Capsule().fill(Color.white.opacity(0.10)))

                Button(action: { coordinator.panelManager.closeWidgetGallery() }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close widget gallery")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)

            Divider().background(Color.white.opacity(0.10))

            HStack(spacing: 0) {
                // Left sidebar: 20 categories with SF Symbols, selected = filled blue capsule
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(WidgetCategory.allCases, id: \.self) { category in
                            let selected = selectedCategory == category
                            Button(action: { selectedCategory = category }) {
                                HStack(spacing: 8) {
                                    Image(systemName: category.symbolName)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .frame(width: 18)
                                    Text(category.rawValue)
                                        .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                                    Spacer()
                                }
                                .foregroundStyle(selected ? .white : Color.white.opacity(0.80))
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(
                                    Capsule().fill(selected ? TilebarTheme.activeBlue : Color.clear)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                }
                .frame(width: 196)

                Divider().background(Color.white.opacity(0.10))

                // Right grid: section headers + live previews at real tile size
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        ForEach(grouped, id: \.0) { category, descriptors in
                            VStack(alignment: .leading, spacing: 12) {
                                HStack(spacing: 6) {
                                    Image(systemName: category.symbolName)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(theme.accentColor)
                                    Text(category.rawValue)
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(.white)
                                }

                                // Real tile-size live previews wrapped nicely
                                LazyVGrid(
                                    columns: [GridItem(.adaptive(minimum: 184, maximum: 280), spacing: 16, alignment: .leading)],
                                    alignment: .leading,
                                    spacing: 16
                                ) {
                                    ForEach(descriptors) { desc in
                                        galleryPreviewCard(desc: desc, theme: theme)
                                    }
                                }
                            }
                        }
                    }
                    .padding(20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 940, height: 560)
        .background(DockGlassBackdrop(theme: theme, cornerRadius: theme.panelRadius))
        .clipShape(RoundedRectangle(cornerRadius: theme.panelRadius, style: .continuous))
    }

    private func galleryPreviewCard(desc: WidgetDescriptor, theme: TilebarTheme) -> some View {
        let alreadyAdded = coordinator.activeProfile.widgets.contains { $0.kind == desc.kind }
        let previewInstance = WidgetInstance(kind: desc.kind, size: desc.defaultSize)
        let w = min(256, DockLayoutMath.tileWidth(for: desc.defaultSize, tileHeight: 88))

        return VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                WidgetTileContentRouter(
                    instance: previewInstance,
                    descriptor: desc,
                    size: desc.defaultSize,
                    coordinator: coordinator
                )
                .frame(width: w, height: 88)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75)
                        )
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .allowsHitTesting(false)

                if alreadyAdded {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.white, TilebarTheme.positiveGreen)
                        .offset(x: 5, y: -5)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 16))
            .onTapGesture {
                coordinator.addWidget(kind: desc.kind)
            }
            .onDrag {
                NSItemProvider(object: "tilebar-gallery:\(desc.kind)" as NSString)
            }

            Text(desc.displayName)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
        }
    }

    private func groupByCategory(_ items: [WidgetDescriptor]) -> [(WidgetCategory, [WidgetDescriptor])] {
        var order: [WidgetCategory] = []
        var dict: [WidgetCategory: [WidgetDescriptor]] = [:]
        for item in items {
            if dict[item.category] == nil {
                order.append(item.category)
                dict[item.category] = []
            }
            dict[item.category]?.append(item)
        }
        return order.compactMap { cat in dict[cat].map { (cat, $0) } }
    }
}
