import SwiftUI
import AppKit
import Combine
import TilebarCore

/// Central `@MainActor` coordinator uniting Tilebar's profiles, shared providers, dock panels,
/// status bar extra, native context menus, widget gallery, wallpaper gallery, Settings, and Onboarding.
@MainActor
public final class TilebarCoordinator: ObservableObject {
    public let profileStore: ProfileStore
    public let preferences: TilebarPreferences
    public let permissions: PermissionService

    // Shared data providers (§4 — one instance each, subscriber-counted)
    public let clock = ClockTicker()
    public let systemStats = SystemStatsProvider()
    public let nowPlaying = NowPlayingProvider()
    public let calendar: CalendarProvider
    public let reminders: RemindersProvider
    public let weather: WeatherProvider
    public let quotes = QuotesProvider()
    public let audio = AudioProvider()
    public let files = FilesProvider()
    public let screenshots: ScreenshotProvider
    public let connectedServices: ConnectedServicesProvider
    public let quickToggles = QuickTogglesController()
    public let wallpapers = WallpaperService()
    public let interactive = InteractiveWidgetsStore()

    public let panelManager = DockPanelManager()

    @Published public var workspace: TilebarWorkspaceData
    @Published public var isEditMode: Bool = false {
        didSet {
            if isEditMode {
                panelManager.expandFromDot()
            } else {
                panelManager.updateAllPanelFrames()
                panelManager.evaluateHoverState()
            }
        }
    }
    @Published public var focusedWidgetID: UUID?
    @Published public var profileTransitionTick: Int = 0

    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var customizeWindow: NSWindow?
    private var activeProviderKeys: Set<String> = []
    private var cancellables = Set<AnyCancellable>()

    public init() {
        let prefs = TilebarPreferences.shared
        let perms = PermissionService.shared
        self.preferences = prefs
        self.permissions = perms
        self.calendar = CalendarProvider(permissions: perms)
        self.reminders = RemindersProvider(permissions: perms)
        self.weather = WeatherProvider(preferences: prefs)
        self.screenshots = ScreenshotProvider(preferences: prefs)
        self.connectedServices = ConnectedServicesProvider(keychain: .shared, preferences: prefs)

        do {
            self.profileStore = try ProfileStore()
        } catch {
            fatalError("Could not initialize Tilebar ProfileStore: \(error)")
        }

        self.workspace = profileStore.loadWorkspace()
        // Upgrade unconnected starter Linear widget in Developer profile to Jira Active Sprint
        if KeychainStore.shared.token(for: .linear) == nil,
           let devIdx = workspace.profiles.firstIndex(where: { $0.name == "Developer" }),
           let linIdx = workspace.profiles[devIdx].widgets.firstIndex(where: { $0.kind == "dev.linear" }) {
            workspace.profiles[devIdx].widgets[linIdx] = WidgetInstance(kind: "dev.jira", size: .s3)
            if let ghIdx = workspace.profiles[devIdx].widgets.firstIndex(where: { $0.kind == "dev.github" }) {
                workspace.profiles[devIdx].widgets[ghIdx].size = .s3
            }
            try? profileStore.saveWorkspace(workspace)
        }
        self.wallpapers.reloadWallpapers(customFolders: workspace.customWallpaperFolders)

        // Forward 1-second clock ticks to interactive utility timers when subscribed
        clock.$now
            .dropFirst()
            .sink { [weak self] _ in
                self?.interactive.tickOneSecond()
            }
            .store(in: &cancellables)

        // Refresh Calendar/Reminders automatically if user grants permissions in System Settings
        permissions.$statuses
            .dropFirst()
            .sink { [weak self] _ in
                self?.calendar.refreshNow()
                self?.reminders.refreshNow()
            }
            .store(in: &cancellables)
    }

    public func start() {
        syncStatusBarVisibility()
        syncProviderSubscriptions()
        panelManager.configure(coordinator: self)

        if !preferences.hasCompletedOnboarding {
            openOnboardingWindow()
        }
    }

    public var activeProfile: DockProfile {
        workspace.profiles.first(where: { $0.id == workspace.activeProfileID })
            ?? workspace.profiles.first
            ?? ProfileStore.starterDailyProfile()
    }

    public var focusedWidget: WidgetInstance? {
        guard let id = focusedWidgetID else { return nil }
        return activeProfile.widgets.first(where: { $0.id == id })
    }

    public func currentTheme(reduceTransparency: Bool = false, reduceMotion: Bool = false) -> TilebarTheme {
        TilebarTheme(
            preferences: preferences,
            reduceTransparency: reduceTransparency,
            reduceMotion: reduceMotion,
            desktopLuminance: panelManager.desktopLuminance,
            wallpaperTintRGB: panelManager.wallpaperTintRGB
        )
    }

    // MARK: - Provider Subscription Management (stops polling when unused!)

    public func syncProviderSubscriptions() {
        let kinds = Set(activeProfile.widgets.map(\.kind))
        let token = "active-dock"

        let needsClock = kinds.contains { $0.hasPrefix("clock.") || $0 == "system.clipboard" || $0 == "media.voiceMemo" }
        let needsStats = kinds.contains { ["system.battery", "system.cpu", "system.ram", "system.network", "system.downUp", "system.storage"].contains($0) }
        let needsMedia = kinds.contains { $0.hasPrefix("media.nowPlaying") }
        let needsCal = kinds.contains { $0.hasPrefix("calendar.") }
        let needsRem = kinds.contains { $0.hasPrefix("reminders.") }
        let needsWeather = kinds.contains { $0.hasPrefix("weather.") || $0 == "clock.todayWeather" || $0 == "calendar.sevenDaysWeather" }
        let needsQuotes = kinds.contains { $0.hasPrefix("finance.") }
        let needsAudio = kinds.contains { ["system.audioOutput", "system.appVolume", "system.micMute", "calendar.meetingCenter"].contains($0) }
        let needsFiles = kinds.contains { ["apps.downloads", "apps.recentFiles", "apps.finderSearch"].contains($0) }
        let needsShots = kinds.contains { $0 == "system.recentScreenshots" }
        let needsConnected = kinds.contains { WidgetCatalogRegistry.descriptor(for: $0)?.connectedService != nil }

        if needsClock { clock.subscribe(token) } else { clock.unsubscribe(token) }
        if needsStats { systemStats.subscribe(token, interval: preferences.statsRefreshIntervalSeconds) } else { systemStats.unsubscribe(token) }
        if needsMedia { nowPlaying.subscribe(token) } else { nowPlaying.unsubscribe(token) }
        if needsCal { calendar.subscribe(token) } else { calendar.unsubscribe(token) }
        if needsRem { reminders.subscribe(token) } else { reminders.unsubscribe(token) }
        if needsWeather { weather.subscribe(token) } else { weather.unsubscribe(token) }
        if needsQuotes { quotes.subscribe(token) } else { quotes.unsubscribe(token) }
        if needsAudio { audio.subscribe(token) } else { audio.unsubscribe(token) }
        if needsFiles { files.subscribe(token) } else { files.unsubscribe(token) }
        if needsShots { screenshots.subscribe(token) } else { screenshots.unsubscribe(token) }
        if needsConnected { connectedServices.subscribe(token) } else { connectedServices.unsubscribe(token) }
    }

    public func setAllProvidersPaused(_ paused: Bool) {
        clock.setPaused(paused)
        systemStats.setPaused(paused, interval: preferences.statsRefreshIntervalSeconds)
        nowPlaying.setPaused(paused)
        calendar.setPaused(paused)
        reminders.setPaused(paused)
        weather.setPaused(paused)
        quotes.setPaused(paused)
        audio.setPaused(paused)
        files.setPaused(paused)
        screenshots.setPaused(paused)
        connectedServices.setPaused(paused)
    }

    // MARK: - Profile Management (§6.2)

    public func switchProfile(to id: UUID) {
        guard workspace.profiles.contains(where: { $0.id == id }), workspace.activeProfileID != id else { return }
        workspace.activeProfileID = id
        profileTransitionTick += 1
        persistWorkspace()
        syncProviderSubscriptions()
        panelManager.updateAllPanelFrames()
        if let wpID = activeProfile.wallpaperID {
            wallpapers.applyWallpaperByID(wpID)
        }
    }

    public func createProfile(name: String, duplicateCurrent: Bool) {
        let widgets = duplicateCurrent
            ? activeProfile.widgets.map { WidgetInstance(kind: $0.kind, size: $0.size, config: $0.config, isSeparator: $0.isSeparator) }
            : [WidgetInstance(kind: "clock.timeDate", size: .s2), WidgetInstance(kind: "system.battery", size: .s1)]
        let newProfile = DockProfile(name: name, widgets: widgets)
        workspace.profiles.append(newProfile)
        workspace.activeProfileID = newProfile.id
        profileTransitionTick += 1
        persistWorkspace()
        syncProviderSubscriptions()
        panelManager.updateAllPanelFrames()
    }

    public func duplicateProfile(id: UUID) {
        guard let src = workspace.profiles.first(where: { $0.id == id }) else { return }
        let copy = DockProfile(
            name: "\(src.name) Copy",
            widgets: src.widgets.map { WidgetInstance(kind: $0.kind, size: $0.size, config: $0.config, isSeparator: $0.isSeparator) },
            wallpaperID: src.wallpaperID
        )
        workspace.profiles.append(copy)
        persistWorkspace()
    }

    public func renameProfile(id: UUID, name: String) {
        guard let idx = workspace.profiles.firstIndex(where: { $0.id == id }) else { return }
        workspace.profiles[idx].name = name
        persistWorkspace()
    }

    public func setProfileDisplayRule(id: UUID, displayMatch: String) {
        guard let idx = workspace.profiles.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = displayMatch.trimmingCharacters(in: .whitespacesAndNewlines)
        workspace.profiles[idx].autoSwitchRule = trimmed.isEmpty ? nil : ProfileAutoSwitchRule(displayNameContains: trimmed)
        persistWorkspace()
    }

    public func deleteProfile(id: UUID) {
        guard workspace.profiles.count > 1 else { return }
        workspace.profiles.removeAll { $0.id == id }
        if workspace.activeProfileID == id, let first = workspace.profiles.first {
            workspace.activeProfileID = first.id
        }
        persistWorkspace()
        syncProviderSubscriptions()
        panelManager.updateAllPanelFrames()
    }

    public func addImportedProfile(_ profile: DockProfile) {
        workspace.profiles.append(profile)
        switchProfile(to: profile.id)
    }

    public func evaluateDisplayAutoSwitch() {
        let displayNames = NSScreen.screens.map(\.localizedName)
        for profile in workspace.profiles {
            if let pattern = profile.autoSwitchRule?.displayNameContains,
               !pattern.isEmpty,
               displayNames.contains(where: { $0.localizedCaseInsensitiveContains(pattern) }) {
                switchProfile(to: profile.id)
                return
            }
        }
    }

    // MARK: - Widget Mutations (Add, Remove, Reorder, Resize, Pin App/Folder)

    public func addWidget(kind: String, at index: Int? = nil) {
        guard let desc = WidgetCatalogRegistry.descriptor(for: kind) else { return }
        let instance = WidgetInstance(kind: kind, size: desc.defaultSize)
        mutateActiveProfile { profile in
            let safeIdx = min(index ?? profile.widgets.count, profile.widgets.count)
            profile.widgets.insert(instance, at: safeIdx)
        }
    }

    public func addSeparator() {
        mutateActiveProfile { $0.widgets.append(.separator()) }
    }

    public func pinApp(bundleID: String, at index: Int? = nil) {
        var cfg = WidgetConfigPayload()
        cfg.stringValues["bundleID"] = bundleID
        let instance = WidgetInstance(kind: "apps.pinnedApp", size: .s1, config: cfg)
        mutateActiveProfile { profile in
            let safeIdx = min(index ?? profile.widgets.count, profile.widgets.count)
            profile.widgets.insert(instance, at: safeIdx)
        }
    }

    public func pinFolder(url: URL, at index: Int? = nil) {
        var cfg = WidgetConfigPayload()
        cfg.stringValues["folderPath"] = url.path
        let instance = WidgetInstance(kind: "apps.folder", size: .s1, config: cfg)
        mutateActiveProfile { profile in
            let safeIdx = min(index ?? profile.widgets.count, profile.widgets.count)
            profile.widgets.insert(instance, at: safeIdx)
        }
    }

    public func removeWidget(id: UUID) {
        mutateActiveProfile { $0.widgets.removeAll { $0.id == id } }
    }

    public func reorderWidget(id: UUID, toIndex: Int) {
        mutateActiveProfile { profile in
            guard let from = profile.widgets.firstIndex(where: { $0.id == id }) else { return }
            let item = profile.widgets.remove(at: from)
            let clamped = max(0, min(toIndex, profile.widgets.count))
            profile.widgets.insert(item, at: clamped)
        }
    }

    public func updateWidget(_ updated: WidgetInstance) {
        mutateActiveProfile { profile in
            if let idx = profile.widgets.firstIndex(where: { $0.id == updated.id }) {
                profile.widgets[idx] = updated
            }
        }
    }

    public func stepWidgetSize(_ instance: WidgetInstance, direction: Int) {
        guard let desc = WidgetCatalogRegistry.descriptor(for: instance.kind),
              let curIdx = desc.supportedSizes.firstIndex(of: instance.size) else { return }
        let nextIdx = max(0, min(desc.supportedSizes.count - 1, curIdx + direction))
        var copy = instance
        copy.size = desc.supportedSizes[nextIdx]
        updateWidget(copy)
    }

    public func cycleWidgetSize(_ instance: WidgetInstance) {
        guard let desc = WidgetCatalogRegistry.descriptor(for: instance.kind),
              let curIdx = desc.supportedSizes.firstIndex(of: instance.size) else { return }
        let nextIdx = (curIdx + 1) % desc.supportedSizes.count
        var copy = instance
        copy.size = desc.supportedSizes[nextIdx]
        updateWidget(copy)
    }

    private func mutateActiveProfile(_ body: (inout DockProfile) -> Void) {
        guard let idx = workspace.profiles.firstIndex(where: { $0.id == workspace.activeProfileID }) else { return }
        body(&workspace.profiles[idx])
        persistWorkspace()
        syncProviderSubscriptions()
        panelManager.updateAllPanelFrames()
    }

    // MARK: - Floating Positions & Wallpapers

    public func floatingOrigin(forDisplayKey key: String) -> CGPoint? {
        workspace.floatingPositionsByDisplay[key]?.cgPoint
    }

    public func saveFloatingOrigin(_ point: CGPoint, forDisplayKey key: String) {
        workspace.floatingPositionsByDisplay[key] = SavedPoint(x: point.x, y: point.y)
        persistWorkspace()
    }

    public func applyWallpaper(_ item: WallpaperItem) {
        wallpapers.applyWallpaper(item)
        mutateActiveProfile { $0.wallpaperID = item.id }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            self.panelManager.rebuildPanels()
        }
    }

    public func addCustomWallpaperFolder(_ path: String) {
        if !workspace.customWallpaperFolders.contains(path) {
            workspace.customWallpaperFolders.append(path)
            persistWorkspace()
            wallpapers.reloadWallpapers(customFolders: workspace.customWallpaperFolders)
        }
    }

    public func persistWorkspace() {
        try? profileStore.saveWorkspace(workspace)
    }

    // MARK: - Interactions, Keyboard Navigation & Popovers

    public func toggleEditMode() {
        isEditMode.toggle()
        if isEditMode {
            panelManager.closePopover()
        }
    }

    public func allowTemporaryKeyFocus() {
        panelManager.allowTemporaryKeyFocus()
    }

    public func openPopover(for instance: WidgetInstance) {
        panelManager.showWidgetPopover(for: instance)
    }

    public func closePopover() {
        panelManager.closePopover()
    }

    public func performPrimaryAction(for instance: WidgetInstance) {
        guard let desc = WidgetCatalogRegistry.descriptor(for: instance.kind) else { return }
        // If a required macOS permission is missing, clicking anywhere on the tile requests it directly
        if let missingPerm = permissions.firstMissingPermission(in: desc.requiredPermissions) {
            permissions.request(missingPerm)
            return
        }
        // If a connected service (GitHub, Jira, Stripe, etc.) has no token yet, open its floating Connect/Customize
        // sheet first (stays above the browser!), then open the browser authorization page.
        if let service = desc.connectedService, KeychainStore.shared.token(for: service)?.isEmpty != false {
            openCustomizeSheet(for: instance)
            if service == .github {
                GitHubAPIClient.openBrowserAuthPage()
            } else if service == .jira {
                JiraAPIClient.openBrowserAuthPage()
            }
            return
        }
        if desc.hasPopover {
            panelManager.showWidgetPopover(for: instance)
            return
        }
        if instance.kind.hasPrefix("weather.") {
            openCustomizeSheet(for: instance)
        } else if instance.kind == "clock.drinkWater" {
            interactive.logDrinkWater()
        } else if instance.kind == "clock.posture" {
            interactive.resetPosture()
        } else if instance.kind == "system.colorPicker" {
            interactive.pickColor()
        } else if instance.kind == "system.micMute" {
            audio.toggleMicMute()
        }
    }

    public func moveKeyboardFocus(by delta: Int) {
        let tiles = activeProfile.widgets.filter { !$0.isSeparator }
        guard !tiles.isEmpty else { return }
        let idx = tiles.firstIndex(where: { $0.id == focusedWidgetID }) ?? 0
        let next = (idx + delta + tiles.count) % tiles.count
        focusedWidgetID = tiles[next].id
    }

    // MARK: - Native Context Menus (§6.1)

    public func widgetSpecificMenuActions(for instance: WidgetInstance, descriptor: WidgetDescriptor) -> [MenuAction] {
        var items: [MenuAction] = []
        if instance.kind == "clock.drinkWater" {
            items.append(MenuAction(title: "Set Interval: 30 min") { self.interactive.setWaterInterval(minutes: 30) })
            items.append(MenuAction(title: "Set Interval: 45 min") { self.interactive.setWaterInterval(minutes: 45) })
            items.append(MenuAction(title: "Set Interval: 60 min") { self.interactive.setWaterInterval(minutes: 60) })
            items.append(MenuAction(title: "Restart Reminder") { self.interactive.logDrinkWater() })
        } else if instance.kind == "clock.timer" {
            items.append(MenuAction(title: "5 Minutes") { self.interactive.setTimerDuration(minutes: 5) })
            items.append(MenuAction(title: "15 Minutes") { self.interactive.setTimerDuration(minutes: 15) })
            items.append(MenuAction(title: "25 Minutes") { self.interactive.setTimerDuration(minutes: 25) })
        } else if let service = descriptor.connectedService {
            items.append(MenuAction(title: "Refresh \(service.rawValue)") {
                self.connectedServices.refresh(service: service, config: instance.config, force: true)
            })
        }
        return items
    }

    public func buildTileContextMenu(for instance: WidgetInstance, descriptor: WidgetDescriptor) -> (NSMenu, TileMenuTarget) {
        let target = TileMenuTarget(coordinator: self, instance: instance, descriptor: descriptor)
        let menu = NSMenu(title: descriptor.displayName)
        menu.autoenablesItems = false

        let customActions = widgetSpecificMenuActions(for: instance, descriptor: descriptor)
        for (idx, act) in customActions.enumerated() {
            let item = NSMenuItem(title: act.title, action: #selector(TileMenuTarget.runCustomAction(_:)), keyEquivalent: "")
            item.target = target
            item.tag = idx
            menu.addItem(item)
        }
        target.customActions = customActions
        if !customActions.isEmpty { menu.addItem(.separator()) }

        menu.addItem(makeMenuItem("Customize…", target: target, action: #selector(TileMenuTarget.customize)))
        if descriptor.supportedSizes.count > 1 {
            menu.addItem(makeMenuItem("Cycle Size (\(instance.size.displayName))", target: target, action: #selector(TileMenuTarget.cycleSize)))
        }
        menu.addItem(makeMenuItem("Remove", target: target, action: #selector(TileMenuTarget.remove)))
        menu.addItem(.separator())
        menu.addItem(makeMenuItem(isEditMode ? "Done Editing" : "Edit Dock", target: target, action: #selector(TileMenuTarget.toggleEdit)))
        menu.addItem(makeMenuItem("Widget Gallery…", target: target, action: #selector(TileMenuTarget.openGallery)))
        menu.addItem(makeMenuItem("Wallpapers…", target: target, action: #selector(TileMenuTarget.openWallpapers)))
        menu.addItem(makeMenuItem("Settings…", target: target, action: #selector(TileMenuTarget.openSettings)))
        return (menu, target)
    }

    public func buildDockBackgroundMenu() -> NSMenu {
        let menu = NSMenu(title: "Tilebar")
        menu.addItem(makeMenuItem(isEditMode ? "Done Editing" : "Edit Dock", target: self, action: #selector(menuToggleEdit)))
        menu.addItem(makeMenuItem("Add Widgets…", target: self, action: #selector(menuOpenGallery)))
        menu.addItem(makeMenuItem("Wallpapers…", target: self, action: #selector(menuOpenWallpapers)))
        menu.addItem(.separator())
        menu.addItem(makeMenuItem("Settings…", target: self, action: #selector(menuOpenSettings)))
        menu.addItem(.separator())
        menu.addItem(makeMenuItem("Quit Tilebar", target: self, action: #selector(menuQuit)))
        return menu
    }

    // MARK: - Status Bar Extra (optional / hideable per §0)

    public func syncStatusBarVisibility() {
        if preferences.showMenuBarIcon {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
                let icon = NSImage(systemSymbolName: "dock.rectangle", accessibilityDescription: "Tilebar")
                icon?.isTemplate = true
                item.button?.image = icon
                item.menu = buildDockBackgroundMenu()
                statusItem = item
            }
        } else if let existing = statusItem {
            NSStatusBar.system.removeStatusItem(existing)
            statusItem = nil
        }
    }

    // MARK: - Windows (Settings, Onboarding, Customize)

    public func openSettingsWindow() {
        if settingsWindow == nil {
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 780, height: 560),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            win.title = "Tilebar Settings"
            win.isReleasedWhenClosed = false
            win.center()
            win.contentView = NSHostingView(rootView: TilebarSettingsView(coordinator: self))
            settingsWindow = win
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func openOnboardingWindow() {
        if onboardingWindow == nil {
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 640, height: 440),
                styleMask: [.borderless, .titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            win.titleVisibility = .hidden
            win.titlebarAppearsTransparent = true
            win.isOpaque = false
            win.backgroundColor = .clear
            win.isReleasedWhenClosed = false
            win.center()
            win.contentView = NSHostingView(rootView: TilebarOnboardingView(coordinator: self) { [weak self] in
                self?.onboardingWindow?.close()
            })
            onboardingWindow = win
        }
        onboardingWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func openCustomizeSheet(for instance: WidgetInstance) {
        guard let desc = WidgetCatalogRegistry.descriptor(for: instance.kind) else { return }
        closeCustomizeSheet()
        let hosting = NSHostingView(rootView: WidgetCustomizeFormView(instance: instance, descriptor: desc, coordinator: self))
        let fit = hosting.fittingSize
        let size = NSSize(width: max(440, fit.width), height: max(340, fit.height + 56))

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.title = "Customize \(desc.displayName)"
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.contentView = hosting
        panel.center()
        customizeWindow = panel
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func closeCustomizeSheet() {
        customizeWindow?.close()
        customizeWindow = nil
    }

    private func makeMenuItem(_ title: String, target: AnyObject, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = target
        return item
    }

    @objc private func menuToggleEdit() { toggleEditMode() }
    @objc private func menuOpenGallery() { panelManager.showWidgetGallery() }
    @objc private func menuOpenWallpapers() { panelManager.showWallpaperGallery() }
    @objc private func menuOpenSettings() { openSettingsWindow() }
    @objc private func menuQuit() { NSApp.terminate(nil) }
}

@MainActor
public final class TileMenuTarget: NSObject {
    weak var coordinator: TilebarCoordinator?
    let instance: WidgetInstance
    let descriptor: WidgetDescriptor
    var customActions: [MenuAction] = []

    init(coordinator: TilebarCoordinator, instance: WidgetInstance, descriptor: WidgetDescriptor) {
        self.coordinator = coordinator
        self.instance = instance
        self.descriptor = descriptor
    }

    @objc func runCustomAction(_ sender: NSMenuItem) {
        guard sender.tag >= 0 && sender.tag < customActions.count else { return }
        customActions[sender.tag].action()
    }

    @objc func customize() { coordinator?.openCustomizeSheet(for: instance) }
    @objc func cycleSize() { coordinator?.cycleWidgetSize(instance) }
    @objc func remove() { coordinator?.removeWidget(id: instance.id) }
    @objc func toggleEdit() { coordinator?.toggleEditMode() }
    @objc func openGallery() { coordinator?.panelManager.showWidgetGallery() }
    @objc func openWallpapers() { coordinator?.panelManager.showWallpaperGallery() }
    @objc func openSettings() { coordinator?.openSettingsWindow() }
}
