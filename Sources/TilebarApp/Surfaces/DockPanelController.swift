import SwiftUI
import AppKit
import Carbon
import TilebarCore

/// Borderless non-activating NSPanel that NEVER steals focus from the frontmost app on widget clicks
/// unless `allowKeyForInput` is explicitly toggled on (e.g. Finder/Web search field or `⌃⌥D` keyboard focus).
public final class TilebarDockPanel: NSPanel {
    public var allowKeyForInput: Bool = false
    public var onKeyDownEvent: ((NSEvent) -> Bool)?

    public override var canBecomeKey: Bool { allowKeyForInput }
    public override var canBecomeMain: Bool { false }

    public override func keyDown(with event: NSEvent) {
        if let handler = onKeyDownEvent, handler(event) {
            return
        }
        super.keyDown(with: event)
    }
}

/// Manages one borderless `TilebarDockPanel` per enabled display, position modes (Bottom/Top/Floating),
/// auto-hide edge reveal (200 ms), full-screen app hiding, display sleep/wake pausing, and floating popovers.
@MainActor
public final class DockPanelManager: ObservableObject {
    @Published public var isExpanded: Bool = false
    @Published public var isProfilePopoverOpen: Bool = false
    @Published public var isAutoHidden: Bool = false
    @Published public var desktopLuminance: Double = 0.3
    @Published public var wallpaperTintRGB: (r: Double, g: Double, b: Double) = (0.12, 0.14, 0.18)

    private var panelsByDisplayKey: [String: TilebarDockPanel] = [:]
    private var popoverPanel: NSPanel?
    private var galleryPanel: NSPanel?
    private var wallpaperPanel: NSPanel?
    private var clickOutsideMonitor: Any?
    private var mouseMoveMonitor: Any?
    private var localMouseMoveMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var activeAppObserver: NSObjectProtocol?
    private var autoHideTimer: Timer?
    private var edgeRevealWorkItem: DispatchWorkItem?
    private var dotCollapseWorkItem: DispatchWorkItem?
    private var hotKeyHandlerRef: EventHandlerRef?
    private var hotKeyRef: EventHotKeyRef?

    private weak var coordinator: TilebarCoordinator?

    public static let switcherHeadroom: CGFloat = 44 // Space above dock for floating profile switcher / Done capsule

    public init() {}

    public func configure(coordinator: TilebarCoordinator) {
        self.coordinator = coordinator
        self.isExpanded = !coordinator.preferences.collapseToDotEnabled
        installSystemObservers()
        installGlobalKeyboardShortcut()
        rebuildPanels()
    }

    deinit {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        if let sleepObserver { NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        if let activeAppObserver { NSWorkspace.shared.notificationCenter.removeObserver(activeAppObserver) }
        if let clickOutsideMonitor { NSEvent.removeMonitor(clickOutsideMonitor) }
        if let mouseMoveMonitor { NSEvent.removeMonitor(mouseMoveMonitor) }
        if let localMouseMoveMonitor { NSEvent.removeMonitor(localMouseMoveMonitor) }
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let hotKeyHandlerRef { RemoveEventHandler(hotKeyHandlerRef) }
    }

    public var isCollapsedToDot: Bool {
        guard let coordinator else { return false }
        guard coordinator.preferences.collapseToDotEnabled else { return false }
        if isExpanded || coordinator.isEditMode || isProfilePopoverOpen || coordinator.focusedWidgetID != nil {
            return false
        }
        if popoverPanel?.isVisible == true || galleryPanel?.isVisible == true || wallpaperPanel?.isVisible == true {
            return false
        }
        return true
    }

    public func expandFromDot() {
        dotCollapseWorkItem?.cancel()
        dotCollapseWorkItem = nil
        if !isExpanded {
            isExpanded = true
            coordinator?.permissions.refreshAll()
            updateAllPanelFrames()
            updateProviderPauseState()
        }
    }

    public func collapseToDotIfAllowed() {
        guard let coordinator, coordinator.preferences.collapseToDotEnabled else { return }
        guard !coordinator.isEditMode,
              !isProfilePopoverOpen,
              coordinator.focusedWidgetID == nil,
              popoverPanel?.isVisible != true,
              galleryPanel?.isVisible != true,
              wallpaperPanel?.isVisible != true else { return }

        if isExpanded {
            isExpanded = false
            updateAllPanelFrames()
            updateProviderPauseState()
        }
    }

    public func setCollapseToDotEnabled(_ enabled: Bool) {
        dotCollapseWorkItem?.cancel()
        dotCollapseWorkItem = nil
        isExpanded = !enabled
        rebuildPanels()
    }

    // MARK: - Multi-Display Panel Lifecycle

    public func rebuildPanels() {
        guard let coordinator else { return }
        let targets = targetScreens()
        let activeKeys = Set(targets.map { Self.displayKey(for: $0) })

        // Close panels for removed displays
        for (key, panel) in panelsByDisplayKey where !activeKeys.contains(key) {
            panel.orderOut(nil)
            panelsByDisplayKey.removeValue(forKey: key)
        }

        // Sample wallpaper brightness from primary target screen for adaptive glass contrast
        if let firstScreen = targets.first {
            let sampled = WallpaperService.sampleDesktopAppearance(for: firstScreen)
            desktopLuminance = sampled.luminance
            wallpaperTintRGB = sampled.rgb
        }

        for screen in targets {
            let key = Self.displayKey(for: screen)
            let panel: TilebarDockPanel
            if let existing = panelsByDisplayKey[key] {
                panel = existing
            } else {
                panel = makeDockPanel(displayKey: key, coordinator: coordinator)
                panelsByDisplayKey[key] = panel
            }

            panel.level = coordinator.preferences.windowLevel == .statusBar ? .statusBar : .floating
            updateFrame(for: panel, on: screen, displayKey: key)

            if shouldHideForFullScreen(on: screen) {
                panel.orderOut(nil)
            } else {
                panel.orderFrontRegardless()
            }
        }

        updateProviderPauseState()
        resetAutoHideTimer()
    }

    public func updateAllPanelFrames() {
        guard let coordinator else { return }
        for screen in targetScreens() {
            let key = Self.displayKey(for: screen)
            if let panel = panelsByDisplayKey[key] {
                panel.level = coordinator.preferences.windowLevel == .statusBar ? .statusBar : .floating
                updateFrame(for: panel, on: screen, displayKey: key)
            }
        }
    }

    public func allowTemporaryKeyFocus() {
        guard let panel = activeDockPanel() else { return }
        panel.allowKeyForInput = true
        panel.makeKey()
    }

    public func releaseKeyFocus() {
        for panel in panelsByDisplayKey.values {
            panel.allowKeyForInput = false
        }
    }

    public func saveFloatingDragDelta(_ delta: CGSize, displayKey: String) {
        guard let coordinator,
              coordinator.preferences.position == .floating,
              let panel = panelsByDisplayKey[displayKey],
              let screen = screenForKey(displayKey) else { return }

        let newOrigin = CGPoint(
            x: panel.frame.origin.x + delta.width,
            y: panel.frame.origin.y - delta.height
        )
        let clamped = DockLayoutMath.dockFrame(
            position: .floating,
            dockSize: panel.frame.size,
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame,
            savedFloatingOrigin: newOrigin
        )
        panel.setFrameOrigin(clamped.origin)
        coordinator.saveFloatingOrigin(clamped.origin, forDisplayKey: displayKey)
    }

    // MARK: - Anchored Widget Popover (§6.5)

    public func showWidgetPopover(for instance: WidgetInstance) {
        guard let coordinator, let descriptor = WidgetCatalogRegistry.descriptor(for: instance.kind) else { return }
        closePopover()
        guard let dockPanel = activeDockPanel() else { return }

        let panel = TilebarDockPanel(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 360),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.allowKeyForInput = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true

        let view = WidgetPopoverContentRouter(instance: instance, descriptor: descriptor, coordinator: coordinator)
        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hosting

        let fitting = hosting.fittingSize
        let size = CGSize(width: max(320, fitting.width), height: min(400, max(180, fitting.height)))
        let x = dockPanel.frame.midX - size.width / 2
        let y: CGFloat
        if coordinator.preferences.position == .top {
            y = dockPanel.frame.minY - size.height - 10
        } else {
            y = dockPanel.frame.maxY - Self.switcherHeadroom + 12
        }
        panel.setFrame(NSRect(origin: CGPoint(x: round(x), y: round(y)), size: size), display: true)
        panel.onKeyDownEvent = { [weak self] ev in
            if ev.keyCode == 53 { self?.closePopover(); return true }
            return false
        }

        popoverPanel = panel
        panel.orderFrontRegardless()
        panel.makeKey()
        installClickOutsideMonitor()
    }

    public func closePopover() {
        popoverPanel?.orderOut(nil)
        popoverPanel = nil
        cleanupClickOutsideMonitorIfIdle()
        evaluateHoverState()
    }

    // MARK: - Widget Gallery Panel (940x560, §6.4)

    public func showWidgetGallery() {
        guard let coordinator else { return }
        closePopover()
        closeWallpaperGallery()

        let size = CGSize(width: 940, height: 560)
        if galleryPanel == nil {
            let panel = TilebarDockPanel(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.allowKeyForInput = true
            panel.level = .statusBar
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.onKeyDownEvent = { [weak self] ev in
                if ev.keyCode == 53 { self?.closeWidgetGallery(); return true }
                return false
            }
            let hosting = NSHostingView(rootView: WidgetGalleryView(coordinator: coordinator))
            hosting.wantsLayer = true
            hosting.layer?.backgroundColor = NSColor.clear.cgColor
            panel.contentView = hosting
            galleryPanel = panel
        }

        if let panel = galleryPanel, let screen = NSScreen.main ?? NSScreen.screens.first {
            let x = screen.visibleFrame.midX - size.width / 2
            let y: CGFloat
            if let dockFrame = activeDockPanel()?.frame, coordinator.preferences.position == .bottom {
                y = min(screen.visibleFrame.maxY - size.height - 16, dockFrame.maxY - Self.switcherHeadroom + 14)
            } else {
                y = screen.visibleFrame.midY - size.height / 2
            }
            panel.setFrame(NSRect(origin: CGPoint(x: round(x), y: round(y)), size: size), display: true)
            panel.orderFrontRegardless()
            panel.makeKey()
            installClickOutsideMonitor()
        }
    }

    public func closeWidgetGallery() {
        galleryPanel?.orderOut(nil)
        cleanupClickOutsideMonitorIfIdle()
        evaluateHoverState()
    }

    // MARK: - Wallpaper Gallery Panel (§6.6)

    public func showWallpaperGallery() {
        guard let coordinator else { return }
        closePopover()
        closeWidgetGallery()

        let size = CGSize(width: 820, height: 520)
        if wallpaperPanel == nil {
            let panel = TilebarDockPanel(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.allowKeyForInput = true
            panel.level = .statusBar
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = true
            panel.onKeyDownEvent = { [weak self] ev in
                if ev.keyCode == 53 { self?.closeWallpaperGallery(); return true }
                return false
            }
            let hosting = NSHostingView(rootView: WallpaperGalleryView(coordinator: coordinator))
            hosting.wantsLayer = true
            hosting.layer?.backgroundColor = NSColor.clear.cgColor
            panel.contentView = hosting
            wallpaperPanel = panel
        }

        if let panel = wallpaperPanel, let screen = NSScreen.main ?? NSScreen.screens.first {
            let x = screen.visibleFrame.midX - size.width / 2
            let y = screen.visibleFrame.midY - size.height / 2
            panel.setFrame(NSRect(origin: CGPoint(x: round(x), y: round(y)), size: size), display: true)
            panel.orderFrontRegardless()
            panel.makeKey()
            installClickOutsideMonitor()
        }
    }

    public func closeWallpaperGallery() {
        wallpaperPanel?.orderOut(nil)
        cleanupClickOutsideMonitorIfIdle()
        evaluateHoverState()
    }

    // MARK: - Internals

    private func makeDockPanel(displayKey: String, coordinator: TilebarCoordinator) -> TilebarDockPanel {
        let panel = TilebarDockPanel(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 148),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.allowKeyForInput = false
        panel.level = coordinator.preferences.windowLevel == .statusBar ? .statusBar : .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false // Shadow applied cleanly to glass bar so switcher headroom stays transparent
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true

        panel.onKeyDownEvent = { [weak self] event in
            self?.handleDockKeyDown(event) ?? false
        }

        let rootView = DockBarRootView(displayKey: displayKey, coordinator: coordinator, panelManager: self)
        let hosting = NSHostingView(rootView: rootView)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hosting
        return panel
    }

    private func updateFrame(for panel: TilebarDockPanel, on screen: NSScreen, displayKey: String) {
        guard let coordinator else { return }
        let savedFloat = coordinator.floatingOrigin(forDisplayKey: displayKey)
        let alignment = coordinator.preferences.horizontalAlignment

        if isCollapsedToDot {
            let dotRect = DockLayoutMath.collapsedDotFrame(
                position: coordinator.preferences.position,
                alignment: alignment,
                screenFrame: screen.frame,
                visibleFrame: screen.visibleFrame,
                savedFloatingOrigin: savedFloat
            )
            panel.setFrame(dotRect, display: true, animate: false)
            return
        }

        let metrics = DockLayoutMath.dockMetrics(
            for: coordinator.activeProfile.widgets,
            tileHeight: coordinator.preferences.tileSizePreset.tileHeight,
            displayWidth: screen.visibleFrame.width,
            includeAddButton: coordinator.isEditMode
        )

        let totalHeight = metrics.dockHeight + Self.switcherHeadroom
        let computed = DockLayoutMath.dockFrame(
            position: coordinator.preferences.position,
            alignment: alignment,
            dockSize: CGSize(width: metrics.visibleDockWidth, height: totalHeight),
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame,
            savedFloatingOrigin: savedFloat,
            isAutoHiddenOffscreen: isAutoHidden && coordinator.preferences.autoHideEnabled && !coordinator.preferences.collapseToDotEnabled
        )
        panel.setFrame(computed, display: true, animate: false)
    }

    private func targetScreens() -> [NSScreen] {
        guard let coordinator else { return NSScreen.screens }
        switch coordinator.preferences.displayMode {
        case .main:
            return [NSScreen.main ?? NSScreen.screens.first].compactMap { $0 }
        case .cursor:
            let mouse = NSEvent.mouseLocation
            let hit = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens.first
            return [hit].compactMap { $0 }
        case .all:
            return NSScreen.screens
        case .specific:
            let name = coordinator.preferences.specificDisplayName
            if let match = NSScreen.screens.first(where: { $0.localizedName == name }) {
                return [match]
            }
            return [NSScreen.main ?? NSScreen.screens.first].compactMap { $0 }
        }
    }

    private func activeDockPanel() -> TilebarDockPanel? {
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }),
           let panel = panelsByDisplayKey[Self.displayKey(for: screen)] {
            return panel
        }
        return panelsByDisplayKey.values.first
    }

    private func screenForKey(_ key: String) -> NSScreen? {
        NSScreen.screens.first { Self.displayKey(for: $0) == key }
    }

    public static func displayKey(for screen: NSScreen) -> String {
        if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return "display-\(num.uint32Value)"
        }
        return screen.localizedName
    }

    private func shouldHideForFullScreen(on screen: NSScreen) -> Bool {
        guard let coordinator, coordinator.preferences.hideInFullScreen else { return false }
        // In a native macOS full-screen Space, menu bar AND Dock (on all edges) are hidden.
        let menuBarMissing = abs(screen.frame.maxY - screen.visibleFrame.maxY) < 2
        let systemDock = DockLayoutMath.detectSystemDockEdge(screenFrame: screen.frame, visibleFrame: screen.visibleFrame)
        return menuBarMissing && systemDock == .hidden
    }

    // MARK: - Auto-hide & System Observers

    public func resetAutoHideTimer() {
        autoHideTimer?.invalidate()
        autoHideTimer = nil
        guard let coordinator, coordinator.preferences.autoHideEnabled, !coordinator.isEditMode else {
            if isAutoHidden {
                isAutoHidden = false
                updateAllPanelFrames()
                updateProviderPauseState()
            }
            return
        }
        let delay = max(1.0, coordinator.preferences.autoHideDelaySeconds)
        autoHideTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.popoverPanel == nil, self.galleryPanel?.isVisible != true else { return }
                self.isAutoHidden = true
                self.updateAllPanelFrames()
                self.updateProviderPauseState()
            }
        }
    }

    private func installSystemObservers() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.rebuildPanels()
                self?.coordinator?.evaluateDisplayAutoSwitch()
            }
        }

        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.coordinator?.setAllProvidersPaused(true) }
        }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.updateProviderPauseState() }
        }

        activeAppObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.rebuildPanels() }
        }

        mouseMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            Task { @MainActor in self?.handleGlobalMouseMove() }
        }
        localMouseMoveMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            Task { @MainActor in self?.handleGlobalMouseMove() }
            return event
        }
    }

    public func evaluateHoverState() {
        handleGlobalMouseMove()
    }

    private func handleGlobalMouseMove() {
        guard let coordinator else { return }
        let mouse = NSEvent.mouseLocation

        if coordinator.preferences.displayMode == .cursor {
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }),
               panelsByDisplayKey[Self.displayKey(for: screen)] == nil {
                rebuildPanels()
            }
        }

        // Hover-from-dot behavior (default ON)
        if coordinator.preferences.collapseToDotEnabled {
            if isCollapsedToDot {
                // Check if cursor is hovering over the dot panel or the bottom/top edge trigger band around it
                let hitDot = panelsByDisplayKey.values.contains { panel in
                    guard panel.isVisible else { return false }
                    var triggerRect = panel.frame.insetBy(dx: -24, dy: -8)
                    if coordinator.preferences.position == .bottom {
                        let extraDown = max(0, triggerRect.minY - (panel.screen?.frame.minY ?? triggerRect.minY))
                        triggerRect.origin.y -= extraDown
                        triggerRect.size.height += extraDown
                    }
                    return triggerRect.contains(mouse)
                }
                if hitDot {
                    expandFromDot()
                }
            } else {
                // Expanded: keep visible while cursor is on the dock window, switcher, or bottom/top edge band
                let overAnyDock = panelsByDisplayKey.values.contains { panel in
                    guard panel.isVisible else { return false }
                    var activeRect = panel.frame.insetBy(dx: -10, dy: -8)
                    if coordinator.preferences.position == .bottom {
                        let extraDown = max(0, activeRect.minY - (panel.screen?.frame.minY ?? activeRect.minY))
                        activeRect.origin.y -= extraDown
                        activeRect.size.height += extraDown
                    }
                    return activeRect.contains(mouse)
                }

                let hasActiveModal = coordinator.isEditMode ||
                    isProfilePopoverOpen ||
                    coordinator.focusedWidgetID != nil ||
                    popoverPanel?.isVisible == true ||
                    galleryPanel?.isVisible == true ||
                    wallpaperPanel?.isVisible == true

                if overAnyDock || hasActiveModal {
                    dotCollapseWorkItem?.cancel()
                    dotCollapseWorkItem = nil
                } else if dotCollapseWorkItem == nil {
                    let work = DispatchWorkItem { [weak self] in
                        guard let self else { return }
                        self.dotCollapseWorkItem = nil
                        let latestMouse = NSEvent.mouseLocation
                        let stillOutside = !self.panelsByDisplayKey.values.contains { panel in
                            panel.isVisible && panel.frame.insetBy(dx: -10, dy: -10).contains(latestMouse)
                        }
                        if stillOutside {
                            self.collapseToDotIfAllowed()
                        }
                    }
                    dotCollapseWorkItem = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(320), execute: work)
                }
            }
            return
        }

        // Legacy full-edge slide auto-hide (only when collapseToDotEnabled is OFF)
        guard coordinator.preferences.autoHideEnabled, isAutoHidden else { return }
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) else { return }
        let nearEdge = coordinator.preferences.position == .top
            ? (screen.frame.maxY - mouse.y <= 34)
            : (mouse.y - screen.frame.minY <= 18)

        if nearEdge {
            if edgeRevealWorkItem == nil {
                let item = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.edgeRevealWorkItem = nil
                    self.isAutoHidden = false
                    self.updateAllPanelFrames()
                    self.updateProviderPauseState()
                    self.resetAutoHideTimer()
                }
                edgeRevealWorkItem = item
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(200), execute: item)
            }
        } else {
            edgeRevealWorkItem?.cancel()
            edgeRevealWorkItem = nil
        }
    }

    private func updateProviderPauseState() {
        let allHidden = isCollapsedToDot || isAutoHidden || panelsByDisplayKey.values.allSatisfy { !$0.isVisible }
        coordinator?.setAllProvidersPaused(allHidden)
    }

    private func installClickOutsideMonitor() {
        if clickOutsideMonitor != nil { return }
        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let mouse = NSEvent.mouseLocation
                if let pop = self.popoverPanel, pop.isVisible, !pop.frame.contains(mouse) {
                    self.closePopover()
                }
                if let gal = self.galleryPanel, gal.isVisible, !gal.frame.contains(mouse) {
                    // Allow drag-and-drop from gallery onto the dock without prematurely closing
                    let overDock = self.panelsByDisplayKey.values.contains { $0.frame.contains(mouse) }
                    if !overDock {
                        self.closeWidgetGallery()
                    }
                }
                if let wp = self.wallpaperPanel, wp.isVisible, !wp.frame.contains(mouse) {
                    self.closeWallpaperGallery()
                }
            }
        }
    }

    private func cleanupClickOutsideMonitorIfIdle() {
        let anyOpen = (popoverPanel?.isVisible == true) || (galleryPanel?.isVisible == true) || (wallpaperPanel?.isVisible == true)
        if !anyOpen, let monitor = clickOutsideMonitor {
            NSEvent.removeMonitor(monitor)
            clickOutsideMonitor = nil
        }
    }

    // MARK: - Global Keyboard Access (⌃⌥D focuses first tile; arrows move; Space/Return activates; ⌘. closes)

    private func installGlobalKeyboardShortcut() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let ptr = Unmanaged.passUnretained(self).toOpaque()
        let cb: EventHandlerUPP = { _, _, userData in
            guard let userData else { return noErr }
            let mgr = Unmanaged<DockPanelManager>.fromOpaque(userData).takeUnretainedValue()
            Task { @MainActor in
                mgr.focusDockForKeyboardNavigation()
            }
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), cb, 1, &spec, ptr, &hotKeyHandlerRef)

        // Default global shortcut: ⌃⌥D (keyCode 2 = D, controlKey | optionKey)
        let hkID = EventHotKeyID(signature: 0x544C4252, id: 1) // 'TLBR'
        RegisterEventHotKey(2, UInt32(controlKey | optionKey), hkID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    public func focusDockForKeyboardNavigation() {
        guard let coordinator else { return }
        expandFromDot()
        guard let panel = activeDockPanel() else { return }
        if isAutoHidden {
            isAutoHidden = false
            updateAllPanelFrames()
        }
        coordinator.focusedWidgetID = coordinator.activeProfile.widgets.first(where: { !$0.isSeparator })?.id
        panel.allowKeyForInput = true
        panel.makeKey()
    }

    private func handleDockKeyDown(_ event: NSEvent) -> Bool {
        guard let coordinator else { return false }
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let code = event.keyCode

        // ⌘, opens Settings while dock is focused (§0)
        if mods.contains(.command) && code == 43 {
            coordinator.openSettingsWindow()
            return true
        }
        // ⌘E toggles Edit Dock (§6.3)
        if mods.contains(.command) && code == 14 {
            coordinator.toggleEditMode()
            return true
        }
        // ⌘. or Esc releases focus (§9)
        if (mods.contains(.command) && code == 47) || code == 53 {
            coordinator.focusedWidgetID = nil
            releaseKeyFocus()
            return true
        }
        // Left / Right arrows move focused tile
        if code == 123 { coordinator.moveKeyboardFocus(by: -1); return true }
        if code == 124 { coordinator.moveKeyboardFocus(by: 1); return true }
        // Space or Return activates focused tile
        if code == 49 || code == 36 {
            if let focused = coordinator.focusedWidget {
                coordinator.performPrimaryAction(for: focused)
                return true
            }
        }
        return false
    }
}
