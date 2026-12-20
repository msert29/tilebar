import SwiftUI
import AppKit
import UniformTypeIdentifiers
import TilebarCore

/// Root SwiftUI view hosted inside each display's borderless `TilebarDockPanel`.
/// Includes the floating Profile Switcher / Done capsule above the dock and the glass tile bar below.
public struct DockBarRootView: View {
    public let displayKey: String
    @ObservedObject public var coordinator: TilebarCoordinator
    @ObservedObject public var panelManager: DockPanelManager

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isHoveringDock = false
    @State private var isHoveringDot = false
    @State private var isHoveringSwitcher = false
    @State private var draggingWidgetID: UUID?
    @State private var showNewProfilePopover = false
    @State private var newProfileName = ""
    @State private var duplicateCurrentOnCreate = false
    @State private var lastDragTranslation: CGSize = .zero

    public var body: some View {
        let theme = coordinator.currentTheme(reduceTransparency: reduceTransparency, reduceMotion: reduceMotion)

        Group {
            if panelManager.isCollapsedToDot {
                collapsedDotHandle(theme: theme)
                    .transition(.opacity.combined(with: .scale(scale: 0.75)))
            } else {
                VStack(spacing: 8) {
                    // Top headroom: floating Profile Switcher or Edit Mode "Done" capsule (8 pt above dock)
                    topFloatingCapsule(theme: theme)
                        .frame(height: 36)

                    // Main glass dock bar
                    dockBarBody(theme: theme)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
            }
        }
        .animation(theme.springAnimation, value: panelManager.isCollapsedToDot)
        .onHover { hovering in
            withAnimation(theme.springAnimation) {
                isHoveringDock = hovering
            }
            if hovering {
                panelManager.expandFromDot()
                panelManager.resetAutoHideTimer()
            } else {
                panelManager.evaluateHoverState()
            }
        }
        .onChange(of: showNewProfilePopover) { _, open in
            panelManager.isProfilePopoverOpen = open
            if !open {
                panelManager.evaluateHoverState()
            }
        }
    }

    // MARK: - Collapsed Dot Trigger (hover to reveal full Tilebar)

    private func collapsedDotHandle(theme: TilebarTheme) -> some View {
        ZStack {
            Color.clear
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(isHoveringDot ? 0.95 : 0.72), Color.white.opacity(isHoveringDot ? 0.65 : 0.40)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: isHoveringDot ? 28 : 12, height: isHoveringDot ? 10 : 12)
                .overlay(
                    Capsule()
                        .strokeBorder(Color.black.opacity(0.35), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.55), radius: 6, y: 2)
                .shadow(color: theme.accentColor.opacity(isHoveringDot ? 0.55 : 0.20), radius: 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .overlay(
            TileNativeContextMenuOverlay {
                coordinator.buildDockBackgroundMenu()
            }
        )
        .onHover { hovering in
            withAnimation(theme.springAnimation) {
                isHoveringDot = hovering
            }
            if hovering {
                panelManager.expandFromDot()
            }
        }
        .onTapGesture {
            panelManager.expandFromDot()
        }
        .accessibilityLabel("Show Tilebar dock")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Profile Switcher / Done Capsule (§6.2, §6.3)

    @ViewBuilder
    private func topFloatingCapsule(theme: TilebarTheme) -> some View {
        if coordinator.isEditMode {
            HStack(spacing: 8) {
                Button(action: { coordinator.panelManager.showWidgetGallery() }) {
                    Label("Add Widget", systemImage: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(Capsule().fill(Color.white.opacity(0.16)))
                }
                .buttonStyle(.plain)

                Button(action: { coordinator.addSeparator() }) {
                    Label("Separator", systemImage: "line.diagonal")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                }
                .buttonStyle(.plain)

                Button(action: { coordinator.isEditMode = false }) {
                    Text("Done")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .background(Capsule().fill(theme.accentColor))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(DockGlassBackdrop(theme: theme, cornerRadius: 18))
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if coordinator.preferences.alwaysShowProfileSwitcher || isHoveringDock || isHoveringSwitcher || showNewProfilePopover {
            HStack(spacing: 4) {
                ForEach(coordinator.workspace.profiles) { profile in
                    let isSelected = profile.id == coordinator.workspace.activeProfileID
                    Button(action: { coordinator.switchProfile(to: profile.id) }) {
                        Text(profile.name)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .frame(height: 24)
                            .background(
                                Capsule().fill(isSelected ? theme.accentColor : Color.white.opacity(0.08))
                            )
                    }
                    .buttonStyle(.plain)
                }

                Button(action: { showNewProfilePopover.toggle() }) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showNewProfilePopover, arrowEdge: .top) {
                    newProfilePopoverView
                }
                .accessibilityLabel("Create profile")
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(DockGlassBackdrop(theme: theme, cornerRadius: 16))
            .onHover { isHoveringSwitcher = $0 }
            .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .bottom)))
        } else {
            Color.clear
        }
    }

    private var newProfilePopoverView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Profile").font(.headline)
            TextField("Profile name (e.g. Focus)", text: $newProfileName)
                .textFieldStyle(.roundedBorder)
            Toggle("Duplicate current widgets", isOn: $duplicateCurrentOnCreate)
            HStack {
                Spacer()
                Button("Cancel") { showNewProfilePopover = false }
                Button("Create") {
                    let trimmed = newProfileName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        coordinator.createProfile(name: trimmed, duplicateCurrent: duplicateCurrentOnCreate)
                        newProfileName = ""
                        showNewProfilePopover = false
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 260)
    }

    // MARK: - Glass Dock Bar (§6.1)

    private func dockBarBody(theme: TilebarTheme) -> some View {
        let widgets = coordinator.activeProfile.widgets
        let tileH = theme.tileHeight

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.tileGap) {
                ForEach(Array(widgets.enumerated()), id: \.element.id) { index, instance in
                    if instance.isSeparator {
                        separatorView(instance: instance, theme: theme)
                    } else {
                        DockTileWrapperView(
                            instance: instance,
                            index: index,
                            theme: theme,
                            coordinator: coordinator,
                            isDragging: draggingWidgetID == instance.id
                        )
                        .onDrag {
                            draggingWidgetID = instance.id
                            return NSItemProvider(object: "tilebar-reorder:\(instance.id.uuidString)" as NSString)
                        }
                        .onDrop(of: [.plainText, .text, .fileURL], isTargeted: nil) { providers in
                            handleTileDrop(providers: providers, targetIndex: index)
                        }
                    }
                }

                if coordinator.isEditMode {
                    addWidgetTile(tileHeight: tileH, theme: theme)
                }
            }
            .padding(theme.dockPadding)
        }
        .frame(height: tileH + theme.dockPadding * 2)
        .background(DockGlassBackdrop(theme: theme, cornerRadius: theme.dockRadius))
        .overlay(
            // Native NSMenu on dock background right-click
            TileNativeContextMenuOverlay {
                coordinator.buildDockBackgroundMenu()
            }
        )
        // Long-press on dock background enters Edit Mode (§6.3)
        .onLongPressGesture(minimumDuration: 0.6) {
            if !coordinator.isEditMode {
                coordinator.toggleEditMode()
            }
        }
        // Floating mode drag gesture (§2)
        .simultaneousGesture(
            DragGesture(minimumDistance: 6)
                .onChanged { value in
                    guard coordinator.preferences.position == .floating, !coordinator.isEditMode else { return }
                    let delta = CGSize(
                        width: value.translation.width - lastDragTranslation.width,
                        height: value.translation.height - lastDragTranslation.height
                    )
                    lastDragTranslation = value.translation
                    coordinator.panelManager.saveFloatingDragDelta(delta, displayKey: displayKey)
                }
                .onEnded { _ in
                    lastDragTranslation = .zero
                }
        )
        // Accept apps dropped from Finder to pin them, or widgets dragged from the Gallery
        .onDrop(of: [.fileURL, .plainText], isTargeted: nil) { providers in
            handleTileDrop(providers: providers, targetIndex: widgets.count)
        }
    }

    private func separatorView(instance: WidgetInstance, theme: TilebarTheme) -> some View {
        ZStack {
            Rectangle()
                .fill(Color.white.opacity(0.20))
                .frame(width: 1, height: theme.tileHeight * 0.65)
            if coordinator.isEditMode {
                Button(action: { coordinator.removeWidget(id: instance.id) }) {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(TilebarTheme.alertRed)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(width: DockLayoutMath.separatorWidth, height: theme.tileHeight)
    }

    private func addWidgetTile(tileHeight: CGFloat, theme: TilebarTheme) -> some View {
        Button(action: { coordinator.panelManager.showWidgetGallery() }) {
            VStack(spacing: 4) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(theme.accentColor)
                Text("Add Widget")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: tileHeight, height: tileHeight)
            .background(
                RoundedRectangle(cornerRadius: theme.tileRadius, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .foregroundStyle(Color.white.opacity(0.32))
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add Widget")
    }

    private func handleTileDrop(providers: [NSItemProvider], targetIndex: Int) -> Bool {
        // 1. Reorder existing tile
        if let draggedID = draggingWidgetID {
            withAnimation(coordinator.currentTheme().springAnimation) {
                coordinator.reorderWidget(id: draggedID, toIndex: targetIndex)
            }
            draggingWidgetID = nil
            return true
        }

        // 2. Gallery drag (`tilebar-gallery:<kind>`) or Finder `.app` drop
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                        Task { @MainActor in
                            if url.pathExtension.lowercased() == "app",
                               let bundle = Bundle(url: url),
                               let bid = bundle.bundleIdentifier {
                                coordinator.pinApp(bundleID: bid, at: targetIndex)
                            } else if url.hasDirectoryPath {
                                coordinator.pinFolder(url: url, at: targetIndex)
                            }
                        }
                    }
                }
                return true
            }
            if provider.canLoadObject(ofClass: NSString.self) {
                _ = provider.loadObject(ofClass: NSString.self) { obj, _ in
                    guard let str = obj as? String, str.hasPrefix("tilebar-gallery:") else { return }
                    let kind = String(str.dropFirst("tilebar-gallery:".count))
                    Task { @MainActor in
                        coordinator.addWidget(kind: kind, at: targetIndex)
                    }
                }
                return true
            }
        }
        return false
    }
}

// MARK: - Individual Tile Wrapper (Hover 1.02 scale, Edit Mode Red ⊖ + Edge Resize, Native NSMenu)

private struct DockTileWrapperView: View {
    let instance: WidgetInstance
    let index: Int
    let theme: TilebarTheme
    @ObservedObject var coordinator: TilebarCoordinator
    let isDragging: Bool

    @State private var isHovered = false
    @State private var isPressed = false
    @State private var isVisibleInTransition = true
    @State private var menuRetainer: AnyObject?

    private var descriptor: WidgetDescriptor {
        WidgetCatalogRegistry.descriptor(for: instance.kind)
            ?? WidgetDescriptor(kind: instance.kind, displayName: "Widget", category: .all, symbolName: "square.grid.2x2")
    }

    var body: some View {
        let tileW = DockLayoutMath.tileWidth(for: instance.size, tileHeight: theme.tileHeight)
        let isFocused = coordinator.focusedWidgetID == instance.id

        ZStack(alignment: .topTrailing) {
            WidgetTileContentRouter(
                instance: instance,
                descriptor: descriptor,
                size: instance.size,
                coordinator: coordinator
            )
            .frame(width: tileW, height: theme.tileHeight)
            .background(
                RoundedRectangle(cornerRadius: theme.tileRadius, style: .continuous)
                    .fill(isPressed ? theme.tilePressedBG : (isHovered ? theme.tileHoverBG : theme.tileBG))
            )
            .clipShape(RoundedRectangle(cornerRadius: theme.tileRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: theme.tileRadius, style: .continuous)
                    .strokeBorder(
                        isFocused ? theme.accentColor : Color.white.opacity(isHovered ? 0.16 : 0.06),
                        lineWidth: isFocused ? 2 : 0.75
                    )
            )
            .overlay(
                TileNativeContextMenuOverlay {
                    let (menu, retainer) = coordinator.buildTileContextMenu(for: instance, descriptor: descriptor)
                    DispatchQueue.main.async { self.menuRetainer = retainer }
                    return menu
                }
            )
            .contentShape(RoundedRectangle(cornerRadius: theme.tileRadius, style: .continuous))
            .scaleEffect(isHovered && !coordinator.isEditMode ? 1.02 : (isVisibleInTransition ? 1.0 : 0.86))
            .opacity(isDragging ? 0.45 : (isVisibleInTransition ? 1.0 : 0.0))
            .animation(theme.springAnimation, value: isHovered)
            .animation(theme.springAnimation, value: instance.size)
            .onHover { isHovered = $0 }
            .onLongPressGesture(minimumDuration: 0.45) {
                coordinator.openCustomizeSheet(for: instance)
            }
            .onTapGesture {
                guard !coordinator.isEditMode else { return }
                coordinator.performPrimaryAction(for: instance)
            }

            // Edit Mode controls: top-right red ⊖ badge + right-edge resize handle (§6.3)
            if coordinator.isEditMode {
                Button(action: {
                    withAnimation(theme.springAnimation) {
                        coordinator.removeWidget(id: instance.id)
                    }
                }) {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 18))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, TilebarTheme.alertRed)
                }
                .buttonStyle(.plain)
                .offset(x: 6, y: -6)
                .accessibilityLabel("Remove \(descriptor.displayName)")

                if descriptor.supportedSizes.count > 1 {
                    resizeEdgeHandle(tileHeight: theme.tileHeight)
                }
            }
        }
        .onChange(of: coordinator.profileTransitionTick) { _, _ in
            // Staggered 20 ms profile swap animation (§6.2, completes < 300 ms)
            guard !theme.reduceMotion else { return }
            isVisibleInTransition = false
            let delay = min(0.18, Double(index) * 0.02)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(theme.springAnimation) {
                    isVisibleInTransition = true
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(descriptor.displayName)
        .accessibilityAddTraits(.isButton)
    }

    private func resizeEdgeHandle(tileHeight: CGFloat) -> some View {
        VStack {
            Spacer()
            Capsule()
                .fill(Color.white.opacity(0.65))
                .frame(width: 4, height: 22)
                .padding(.trailing, 3)
            Spacer()
        }
        .frame(width: 14, height: tileHeight)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 12)
                .onEnded { value in
                    if value.translation.width > 18 {
                        coordinator.stepWidgetSize(instance, direction: 1)
                    } else if value.translation.width < -18 {
                        coordinator.stepWidgetSize(instance, direction: -1)
                    }
                }
        )
        .onTapGesture {
            coordinator.cycleWidgetSize(instance)
        }
        .help("Drag edge or click to resize")
    }
}

/// Transparent NSView overlay that pops up genuine native AppKit NSMenu on right-click.
public struct TileNativeContextMenuOverlay: NSViewRepresentable {
    public let menuProvider: () -> NSMenu

    public init(menuProvider: @escaping () -> NSMenu) {
        self.menuProvider = menuProvider
    }

    public func makeNSView(context: Context) -> CatcherView {
        let v = CatcherView()
        v.menuProvider = menuProvider
        return v
    }

    public func updateNSView(_ nsView: CatcherView, context: Context) {
        nsView.menuProvider = menuProvider
    }

    public final class CatcherView: NSView {
        var menuProvider: (() -> NSMenu)?

        public override func hitTest(_ point: NSPoint) -> NSView? {
            if let ev = NSApp.currentEvent,
               ev.type == .rightMouseDown || (ev.type == .leftMouseDown && ev.modifierFlags.contains(.control)) {
                return self
            }
            return nil
        }

        public override func rightMouseDown(with event: NSEvent) {
            if let menu = menuProvider?() {
                NSMenu.popUpContextMenu(menu, with: event, for: self)
            }
        }

        public override func mouseDown(with event: NSEvent) {
            if event.modifierFlags.contains(.control), let menu = menuProvider?() {
                NSMenu.popUpContextMenu(menu, with: event, for: self)
            } else {
                super.mouseDown(with: event)
            }
        }
    }
}
