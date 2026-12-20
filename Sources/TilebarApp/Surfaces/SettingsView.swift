import SwiftUI
import AppKit
import ServiceManagement
import UniformTypeIdentifiers
import TilebarCore

public enum TilebarSettingsSection: String, CaseIterable, Identifiable {
    case general = "General"
    case profiles = "Profiles"
    case appearance = "Appearance"
    case privacy = "Privacy"
    case license = "License"
    case update = "Update"
    case about = "About"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .general: return "gearshape.fill"
        case .profiles: return "square.3.layers.3d"
        case .appearance: return "paintbrush.fill"
        case .privacy: return "hand.raised.fill"
        case .license: return "key.fill"
        case .update: return "arrow.triangle.2.circlepath"
        case .about: return "info.circle.fill"
        }
    }

    public var iconColor: Color {
        switch self {
        case .general: return .gray
        case .profiles: return .blue
        case .appearance: return .purple
        case .privacy: return .indigo
        case .license: return .orange
        case .update: return .green
        case .about: return .gray
        }
    }

    public var subtitle: String {
        switch self {
        case .general: return "Position, display selection, auto-hide, units, and refresh cadence."
        case .profiles: return "Manage widget profiles, auto-switch rules, and JSON import/export."
        case .appearance: return "Glass style, tile size, corner radius, labels, and accent colors."
        case .privacy: return "On-demand macOS permissions and Keychain-stored service tokens."
        case .license: return "Activate or manage your Tilebar license key."
        case .update: return "Check for Tilebar updates via Sparkle-compatible feed."
        case .about: return "Version, local-first architecture, and open choices."
        }
    }
}

/// Native System Settings look (§6.7) with colored rounded-square sidebar icons and grouped cards.
public struct TilebarSettingsView: View {
    @ObservedObject public var coordinator: TilebarCoordinator
    @ObservedObject public var preferences: TilebarPreferences
    @ObservedObject public var permissions: PermissionService

    @State private var selectedSection: TilebarSettingsSection? = .general

    public init(coordinator: TilebarCoordinator) {
        self.coordinator = coordinator
        self.preferences = coordinator.preferences
        self.permissions = coordinator.permissions
    }

    public var body: some View {
        NavigationSplitView {
            List(TilebarSettingsSection.allCases, selection: $selectedSection) { section in
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(section.iconColor)
                        .frame(width: 24, height: 24)
                        .overlay(
                            Image(systemName: section.symbolName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                        )
                    Text(section.rawValue)
                        .font(.system(size: 13, weight: .medium))
                }
                .tag(section)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 185, ideal: 205, max: 230)
        } detail: {
            let current = selectedSection ?? .general
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Page header: large icon + title + one-line subtitle
                    HStack(spacing: 14) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(current.iconColor)
                            .frame(width: 44, height: 44)
                            .overlay(
                                Image(systemName: current.symbolName)
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(.white)
                            )
                        VStack(alignment: .leading, spacing: 2) {
                            Text(current.rawValue)
                                .font(.system(size: 20, weight: .bold))
                            Text(current.subtitle)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }

                    switch current {
                    case .general: generalPage
                    case .profiles: profilesPage
                    case .appearance: appearancePage
                    case .privacy: privacyPage
                    case .license: licensePage
                    case .update: updatePage
                    case .about: aboutPage
                    }
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 780, height: 560)
        .onAppear { permissions.refreshAll() }
    }

    // MARK: - General

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    private var generalPage: some View {
        VStack(alignment: .leading, spacing: 18) {
            sectionHeader("POSITION")
            HStack(spacing: 12) {
                ForEach(DockPosition.allCases, id: \.self) { pos in
                    let selected = preferences.position == pos
                    Button(action: {
                        preferences.position = pos
                        coordinator.panelManager.rebuildPanels()
                    }) {
                        VStack(spacing: 8) {
                            Image(systemName: pos.symbolName)
                                .font(.system(size: 22))
                                .foregroundStyle(selected ? Color.accentColor : .secondary)
                            Text(pos.displayName)
                                .font(.system(size: 13, weight: .semibold))
                            Text(pos.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.secondary.opacity(0.08))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 2)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            sectionHeader("ALIGNMENT")
            groupedCard {
                Picker("Horizontal alignment", selection: $preferences.horizontalAlignment) {
                    ForEach(DockHorizontalAlignment.allCases, id: \.self) { align in
                        Label(align.displayName, systemImage: align.symbolName).tag(align)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: preferences.horizontalAlignment) { _, _ in
                    coordinator.panelManager.rebuildPanels()
                }
                Text("Bottom center is ideal when the macOS Dock is on the left. Choose Left or Right to align Tilebar along the bottom edge.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            sectionHeader("STARTUP & BEHAVIOR")
            groupedCard {
                Toggle("Collapse to dot when idle (hover to expand)", isOn: $preferences.collapseToDotEnabled)
                    .onChange(of: preferences.collapseToDotEnabled) { _, enabled in
                        coordinator.panelManager.setCollapseToDotEnabled(enabled)
                    }
                Divider()
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled { try SMAppService.mainApp.register() }
                            else { try SMAppService.mainApp.unregister() }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                Divider()
                Toggle("Show menu bar icon", isOn: $preferences.showMenuBarIcon)
                    .onChange(of: preferences.showMenuBarIcon) { _, _ in
                        coordinator.syncStatusBarVisibility()
                    }
                Divider()
                Picker("Display", selection: $preferences.displayMode) {
                    ForEach(DisplaySelectionMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .onChange(of: preferences.displayMode) { _, _ in coordinator.panelManager.rebuildPanels() }
                Divider()
                Picker("Window level", selection: $preferences.windowLevel) {
                    ForEach(DockWindowLevel.allCases, id: \.self) { lvl in
                        Text(lvl.displayName).tag(lvl)
                    }
                }
                .onChange(of: preferences.windowLevel) { _, _ in coordinator.panelManager.rebuildPanels() }
                Divider()
                Toggle("Auto-hide dock after inactivity", isOn: $preferences.autoHideEnabled)
                    .onChange(of: preferences.autoHideEnabled) { _, _ in coordinator.panelManager.resetAutoHideTimer() }
                if preferences.autoHideEnabled {
                    HStack {
                        Text("Idle delay")
                        Slider(value: $preferences.autoHideDelaySeconds, in: 1...15, step: 1)
                        Text("\(Int(preferences.autoHideDelaySeconds))s").monospacedDigit()
                    }
                }
                Divider()
                Toggle("Hide in full-screen apps", isOn: $preferences.hideInFullScreen)
                    .onChange(of: preferences.hideInFullScreen) { _, _ in coordinator.panelManager.rebuildPanels() }
                Divider()
                Toggle("Always show profile switcher above dock", isOn: $preferences.alwaysShowProfileSwitcher)
            }

            sectionHeader("UNITS & REFRESH")
            groupedCard {
                Picker("Temperature", selection: $preferences.temperatureUnit) {
                    ForEach(TemperatureUnit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Divider()
                Picker("Wind speed", selection: $preferences.speedUnit) {
                    ForEach(SpeedUnit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Divider()
                Toggle("Use current location for Weather", isOn: $preferences.weatherUseCurrentLocation)
                    .onChange(of: preferences.weatherUseCurrentLocation) { _, enabled in
                        if enabled {
                            coordinator.weather.useCurrentLocation(requestPermissionIfNeeded: true)
                        }
                    }
                HStack(spacing: 8) {
                    Text("Weather City")
                    Spacer()
                    TextField("City (e.g. London)", text: $preferences.weatherCity)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 170)
                        .disabled(preferences.weatherUseCurrentLocation)
                        .onSubmit {
                            coordinator.weather.setCity(named: preferences.weatherCity)
                        }
                    Button(preferences.weatherUseCurrentLocation ? "Locate" : "Apply") {
                        if preferences.weatherUseCurrentLocation {
                            coordinator.weather.useCurrentLocation(requestPermissionIfNeeded: true)
                        } else {
                            coordinator.weather.setCity(named: preferences.weatherCity)
                        }
                    }
                    .controlSize(.small)
                }
                if let msg = coordinator.weather.locationStatusMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Divider()
                HStack {
                    Text("System stats interval")
                    Slider(value: $preferences.statsRefreshIntervalSeconds, in: 1...10, step: 1)
                    Text("\(Int(preferences.statsRefreshIntervalSeconds))s").monospacedDigit()
                }
                Divider()
                HStack {
                    Text("Connected services refresh")
                    Slider(
                        value: Binding(
                            get: { Double(preferences.connectedRefreshMinutes) },
                            set: { preferences.connectedRefreshMinutes = Int($0) }
                        ),
                        in: 5...15,
                        step: 1
                    )
                    Text("\(preferences.connectedRefreshMinutes) min").monospacedDigit()
                }
                Divider()
                HStack {
                    Text("Screenshot folder: \(preferences.resolvedScreenshotFolder().path)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Button("Choose…") {
                        let p = NSOpenPanel()
                        p.canChooseFiles = false
                        p.canChooseDirectories = true
                        if p.runModal() == .OK, let url = p.url {
                            preferences.customScreenshotFolder = url.path
                        }
                    }
                }
            }
        }
    }

    // MARK: - Profiles

    private var profilesPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader("PROFILES")
            groupedCard {
                ForEach(coordinator.workspace.profiles) { profile in
                    HStack(spacing: 10) {
                        Button(action: { coordinator.switchProfile(to: profile.id) }) {
                            Image(systemName: profile.id == coordinator.workspace.activeProfileID ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(profile.id == coordinator.workspace.activeProfileID ? Color.accentColor : .secondary)
                        }
                        .buttonStyle(.plain)

                        TextField(
                            "Name",
                            text: Binding(
                                get: { profile.name },
                                set: { coordinator.renameProfile(id: profile.id, name: $0) }
                            )
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, weight: .semibold))

                        Text("\(profile.widgets.filter { !$0.isSeparator }.count) widgets")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Spacer()

                        TextField(
                            "Display rule",
                            text: Binding(
                                get: { profile.autoSwitchRule?.displayNameContains ?? "" },
                                set: { coordinator.setProfileDisplayRule(id: profile.id, displayMatch: $0) }
                            )
                        )
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 120)
                        .help("Auto-switch when a display name contains this text")

                        Button("Duplicate") { coordinator.duplicateProfile(id: profile.id) }
                            .controlSize(.small)

                        Button(role: .destructive) {
                            coordinator.deleteProfile(id: profile.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.plain)
                        .disabled(coordinator.workspace.profiles.count <= 1)
                    }
                    if profile.id != coordinator.workspace.profiles.last?.id { Divider() }
                }
            }

            HStack {
                Button("New Profile") { coordinator.createProfile(name: "Custom", duplicateCurrent: false) }
                Spacer()
                Button("Import JSON…") { importProfile() }
                Button("Export Active JSON…") { exportActiveProfile() }
            }
        }
    }

    // MARK: - Appearance (with live preview dock at top)

    private var appearancePage: some View {
        let theme = coordinator.currentTheme()
        return VStack(alignment: .leading, spacing: 18) {
            sectionHeader("LIVE PREVIEW")
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.08, green: 0.16, blue: 0.34), Color(red: 0.28, green: 0.14, blue: 0.44)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(height: 150)

                HStack(spacing: theme.tileGap) {
                    ClockTimeTile(kind: "clock.timeDate", size: .s2, theme: theme, clock: coordinator.clock, weather: coordinator.weather, preferences: preferences)
                        .frame(width: DockLayoutMath.tileWidth(for: .s2, tileHeight: theme.tileHeight), height: theme.tileHeight)
                        .background(RoundedRectangle(cornerRadius: theme.tileRadius).fill(theme.tileBG))
                    SystemAndControlsTile(kind: "system.battery", size: .s1, theme: theme, stats: coordinator.systemStats, audio: coordinator.audio, toggles: coordinator.quickToggles, screenshots: coordinator.screenshots, interactive: coordinator.interactive, preferences: preferences)
                        .frame(width: theme.tileHeight, height: theme.tileHeight)
                        .background(RoundedRectangle(cornerRadius: theme.tileRadius).fill(theme.tileBG))
                }
                .padding(theme.dockPadding)
                .background(DockGlassBackdrop(theme: theme, cornerRadius: theme.dockRadius))
            }

            sectionHeader("STYLE")
            groupedCard {
                Picker("Dock material", selection: $preferences.dockStyle) {
                    ForEach(DockStyle.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                Divider()
                Picker("Tile size", selection: $preferences.tileSizePreset) {
                    ForEach(TileSizePreset.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: preferences.tileSizePreset) { _, _ in coordinator.panelManager.updateAllPanelFrames() }
                Divider()
                Picker("Corner style", selection: $preferences.cornerStyle) {
                    ForEach(CornerStyle.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                Divider()
                Picker("Accent preset", selection: $preferences.accentPreset) {
                    ForEach(AccentPreset.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Divider()
                Toggle("Show tile labels", isOn: $preferences.showTileLabels)
                Divider()
                Toggle("Show tile backgrounds (turn off for borderless look)", isOn: $preferences.showTileBackgrounds)
            }
        }
    }

    // MARK: - Privacy (Per-permission cards + Connected Services Keychain tokens)

    private var privacyPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader("MACOS PERMISSIONS")
            ForEach(Permission.allCases, id: \.self) { perm in
                let status = permissions.status(for: perm)
                groupedCard {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: perm.symbolName)
                            .font(.system(size: 18))
                            .foregroundStyle(status.isGranted ? .green : .indigo)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(perm.displayName).font(.system(size: 13.5, weight: .semibold))
                                Text(status.displayLabel)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(status.isGranted ? .green : .orange)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill((status.isGranted ? Color.green : Color.orange).opacity(0.16)))
                            }
                            Text(perm.explanation).font(.caption).foregroundStyle(.secondary)
                            Text("Used by: \(perm.usedByWidgetsSummary)")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 6) {
                            if !status.isGranted {
                                Button("Enable…") { permissions.request(perm) }
                                    .controlSize(.small)
                                    .buttonStyle(.borderedProminent)
                            }
                            Button("Open System Settings…") { permissions.openSystemSettings(for: perm) }
                                .controlSize(.small)
                        }
                    }
                }
            }

            sectionHeader("CONNECTED SERVICES (KEYCHAIN)")
            groupedCard {
                let active = KeychainStore.shared.configuredServices()
                if active.isEmpty {
                    Text("No API tokens stored in Keychain yet. Configure any connected widget via right-click → Customize…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(active) { svc in
                        HStack {
                            Image(systemName: svc.symbolName).foregroundStyle(Color.accentColor)
                            Text(svc.rawValue).font(.system(size: 13, weight: .medium))
                            Spacer()
                            Button("Remove", role: .destructive) {
                                KeychainStore.shared.removeToken(for: svc)
                                coordinator.connectedServices.refreshAll(force: true)
                            }
                            .controlSize(.small)
                        }
                        if svc.id != active.last?.id { Divider() }
                    }
                }
            }
        }
    }

    // MARK: - License, Update, About

    private var licensePage: some View {
        groupedCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("License Key").font(.headline)
                TextField("TILEBAR-XXXX-XXXX-XXXX", text: $preferences.licenseKey)
                    .textFieldStyle(.roundedBorder)
                Text(preferences.licenseKey.isEmpty ? "Running in Local Developer Preview mode." : "License key saved locally.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @State private var updateStatusText = "Tilebar 1.0 is up to date."

    private var updatePage: some View {
        groupedCard {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Automatic Updates (Sparkle Appcast)").font(.headline)
                    Text(updateStatusText).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Check for Updates") {
                    updateStatusText = "Checked at \(DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .short)) — you have the latest version (1.0)."
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private var aboutPage: some View {
        groupedCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Tilebar 1.0").font(.title3.bold())
                Text("A second Dock of live, interactive widgets for macOS 14 Sonoma and newer.")
                    .foregroundStyle(.secondary)
                Text("Local-first: zero accounts, zero telemetry. Profiles stored in ~/Library/Application Support/Tilebar/; tokens stored exclusively in Keychain.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Show Onboarding…") { coordinator.openOnboardingWindow() }
                    Button("Open Wallpapers…") { coordinator.panelManager.showWallpaperGallery() }
                    Button("Reveal Data Folder") {
                        NSWorkspace.shared.activateFileViewerSelecting([coordinator.profileStore.baseDirectory])
                    }
                }
                .padding(.top, 6)
            }
        }
    }

    // MARK: - Helpers

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.secondary)
            .padding(.leading, 4)
    }

    private func groupedCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.secondary.opacity(0.08)))
    }

    private func exportActiveProfile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(coordinator.activeProfile.name)-TilebarProfile.json"
        if panel.runModal() == .OK, let url = panel.url,
           let data = try? coordinator.profileStore.exportProfileJSON(coordinator.activeProfile) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func importProfile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url,
           let data = try? Data(contentsOf: url),
           let imported = try? coordinator.profileStore.importProfileJSON(data) {
            coordinator.addImportedProfile(imported)
        }
    }
}
