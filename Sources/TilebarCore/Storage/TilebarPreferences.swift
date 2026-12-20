import Foundation
import AppKit

/// UserDefaults-backed preferences for Tilebar (layouts and profiles live in ProfileStore JSON; tokens in KeychainStore).
@MainActor
public final class TilebarPreferences: ObservableObject {
    public static let shared = TilebarPreferences()
    private let defaults: UserDefaults

    @Published public var showMenuBarIcon: Bool {
        didSet { defaults.set(showMenuBarIcon, forKey: Keys.showMenuBarIcon) }
    }
    @Published public var position: DockPosition {
        didSet { defaults.set(position.rawValue, forKey: Keys.position) }
    }
    @Published public var horizontalAlignment: DockHorizontalAlignment {
        didSet { defaults.set(horizontalAlignment.rawValue, forKey: Keys.horizontalAlignment) }
    }
    @Published public var collapseToDotEnabled: Bool {
        didSet { defaults.set(collapseToDotEnabled, forKey: Keys.collapseToDotEnabled) }
    }
    @Published public var displayMode: DisplaySelectionMode {
        didSet { defaults.set(displayMode.rawValue, forKey: Keys.displayMode) }
    }
    @Published public var specificDisplayName: String {
        didSet { defaults.set(specificDisplayName, forKey: Keys.specificDisplayName) }
    }
    @Published public var windowLevel: DockWindowLevel {
        didSet { defaults.set(windowLevel.rawValue, forKey: Keys.windowLevel) }
    }
    @Published public var autoHideEnabled: Bool {
        didSet { defaults.set(autoHideEnabled, forKey: Keys.autoHideEnabled) }
    }
    @Published public var autoHideDelaySeconds: Double {
        didSet { defaults.set(autoHideDelaySeconds, forKey: Keys.autoHideDelaySeconds) }
    }
    @Published public var hideInFullScreen: Bool {
        didSet { defaults.set(hideInFullScreen, forKey: Keys.hideInFullScreen) }
    }
    @Published public var alwaysShowProfileSwitcher: Bool {
        didSet { defaults.set(alwaysShowProfileSwitcher, forKey: Keys.alwaysShowProfileSwitcher) }
    }
    @Published public var dockStyle: DockStyle {
        didSet { defaults.set(dockStyle.rawValue, forKey: Keys.dockStyle) }
    }
    @Published public var tileSizePreset: TileSizePreset {
        didSet { defaults.set(tileSizePreset.rawValue, forKey: Keys.tileSizePreset) }
    }
    @Published public var cornerStyle: CornerStyle {
        didSet { defaults.set(cornerStyle.rawValue, forKey: Keys.cornerStyle) }
    }
    @Published public var showTileLabels: Bool {
        didSet { defaults.set(showTileLabels, forKey: Keys.showTileLabels) }
    }
    @Published public var showTileBackgrounds: Bool {
        didSet { defaults.set(showTileBackgrounds, forKey: Keys.showTileBackgrounds) }
    }
    @Published public var accentPreset: AccentPreset {
        didSet { defaults.set(accentPreset.rawValue, forKey: Keys.accentPreset) }
    }
    @Published public var temperatureUnit: TemperatureUnit {
        didSet { defaults.set(temperatureUnit.rawValue, forKey: Keys.temperatureUnit) }
    }
    @Published public var speedUnit: SpeedUnit {
        didSet { defaults.set(speedUnit.rawValue, forKey: Keys.speedUnit) }
    }
    @Published public var customScreenshotFolder: String {
        didSet { defaults.set(customScreenshotFolder, forKey: Keys.customScreenshotFolder) }
    }
    @Published public var statsRefreshIntervalSeconds: Double {
        didSet { defaults.set(statsRefreshIntervalSeconds, forKey: Keys.statsRefreshIntervalSeconds) }
    }
    @Published public var connectedRefreshMinutes: Int {
        didSet { defaults.set(connectedRefreshMinutes, forKey: Keys.connectedRefreshMinutes) }
    }
    @Published public var licenseKey: String {
        didSet { defaults.set(licenseKey, forKey: Keys.licenseKey) }
    }
    @Published public var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }
    @Published public var weatherUseCurrentLocation: Bool {
        didSet { defaults.set(weatherUseCurrentLocation, forKey: Keys.weatherUseCurrentLocation) }
    }
    @Published public var weatherCity: String {
        didSet { defaults.set(weatherCity, forKey: Keys.weatherCity) }
    }
    @Published public var weatherLatitude: Double {
        didSet { defaults.set(weatherLatitude, forKey: Keys.weatherLatitude) }
    }
    @Published public var weatherLongitude: Double {
        didSet { defaults.set(weatherLongitude, forKey: Keys.weatherLongitude) }
    }
    @Published public var shownQuickToggles: Set<QuickToggleKind> {
        didSet {
            let raw = shownQuickToggles.map(\.rawValue)
            defaults.set(raw, forKey: Keys.shownQuickToggles)
        }
    }

    private enum Keys {
        static let showMenuBarIcon = "tilebar.showMenuBarIcon"
        static let position = "tilebar.position"
        static let horizontalAlignment = "tilebar.horizontalAlignment"
        static let collapseToDotEnabled = "tilebar.collapseToDotEnabled"
        static let displayMode = "tilebar.displayMode"
        static let specificDisplayName = "tilebar.specificDisplayName"
        static let windowLevel = "tilebar.windowLevel"
        static let autoHideEnabled = "tilebar.autoHideEnabled"
        static let autoHideDelaySeconds = "tilebar.autoHideDelaySeconds"
        static let hideInFullScreen = "tilebar.hideInFullScreen"
        static let alwaysShowProfileSwitcher = "tilebar.alwaysShowProfileSwitcher"
        static let dockStyle = "tilebar.dockStyle"
        static let tileSizePreset = "tilebar.tileSizePreset"
        static let cornerStyle = "tilebar.cornerStyle"
        static let showTileLabels = "tilebar.showTileLabels"
        static let showTileBackgrounds = "tilebar.showTileBackgrounds"
        static let accentPreset = "tilebar.accentPreset"
        static let temperatureUnit = "tilebar.temperatureUnit"
        static let speedUnit = "tilebar.speedUnit"
        static let customScreenshotFolder = "tilebar.customScreenshotFolder"
        static let statsRefreshIntervalSeconds = "tilebar.statsRefreshIntervalSeconds"
        static let connectedRefreshMinutes = "tilebar.connectedRefreshMinutes"
        static let licenseKey = "tilebar.licenseKey"
        static let hasCompletedOnboarding = "tilebar.hasCompletedOnboarding"
        static let weatherUseCurrentLocation = "tilebar.weatherUseCurrentLocation"
        static let weatherCity = "tilebar.weatherCity"
        static let weatherLatitude = "tilebar.weatherLatitude"
        static let weatherLongitude = "tilebar.weatherLongitude"
        static let shownQuickToggles = "tilebar.shownQuickToggles"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.showMenuBarIcon = defaults.object(forKey: Keys.showMenuBarIcon) as? Bool ?? true
        self.position = DockPosition(rawValue: defaults.string(forKey: Keys.position) ?? "") ?? .bottom
        self.horizontalAlignment = DockHorizontalAlignment(rawValue: defaults.string(forKey: Keys.horizontalAlignment) ?? "") ?? .center
        self.collapseToDotEnabled = defaults.object(forKey: Keys.collapseToDotEnabled) as? Bool ?? true
        self.displayMode = DisplaySelectionMode(rawValue: defaults.string(forKey: Keys.displayMode) ?? "") ?? .main
        self.specificDisplayName = defaults.string(forKey: Keys.specificDisplayName) ?? ""
        self.windowLevel = DockWindowLevel(rawValue: defaults.string(forKey: Keys.windowLevel) ?? "") ?? .statusBar
        self.autoHideEnabled = defaults.object(forKey: Keys.autoHideEnabled) as? Bool ?? false
        self.autoHideDelaySeconds = defaults.object(forKey: Keys.autoHideDelaySeconds) as? Double ?? 4.0
        self.hideInFullScreen = defaults.object(forKey: Keys.hideInFullScreen) as? Bool ?? true
        self.alwaysShowProfileSwitcher = defaults.object(forKey: Keys.alwaysShowProfileSwitcher) as? Bool ?? false
        self.dockStyle = DockStyle(rawValue: defaults.string(forKey: Keys.dockStyle) ?? "") ?? .glass
        self.tileSizePreset = TileSizePreset(rawValue: defaults.string(forKey: Keys.tileSizePreset) ?? "") ?? .regular
        self.cornerStyle = CornerStyle(rawValue: defaults.string(forKey: Keys.cornerStyle) ?? "") ?? .rounded
        self.showTileLabels = defaults.object(forKey: Keys.showTileLabels) as? Bool ?? true
        self.showTileBackgrounds = defaults.object(forKey: Keys.showTileBackgrounds) as? Bool ?? true
        self.accentPreset = AccentPreset(rawValue: defaults.string(forKey: Keys.accentPreset) ?? "") ?? .oceanBlue
        self.temperatureUnit = TemperatureUnit(rawValue: defaults.string(forKey: Keys.temperatureUnit) ?? "") ?? .celsius
        self.speedUnit = SpeedUnit(rawValue: defaults.string(forKey: Keys.speedUnit) ?? "") ?? .kmh
        self.customScreenshotFolder = defaults.string(forKey: Keys.customScreenshotFolder) ?? ""
        self.statsRefreshIntervalSeconds = defaults.object(forKey: Keys.statsRefreshIntervalSeconds) as? Double ?? 2.0
        self.connectedRefreshMinutes = defaults.object(forKey: Keys.connectedRefreshMinutes) as? Int ?? 10
        self.licenseKey = defaults.string(forKey: Keys.licenseKey) ?? ""
        self.hasCompletedOnboarding = defaults.object(forKey: Keys.hasCompletedOnboarding) as? Bool ?? false
        self.weatherUseCurrentLocation = defaults.object(forKey: Keys.weatherUseCurrentLocation) as? Bool ?? true
        let defaultCity = Self.defaultCityFromTimeZone()
        self.weatherCity = defaults.string(forKey: Keys.weatherCity) ?? defaultCity
        self.weatherLatitude = defaults.object(forKey: Keys.weatherLatitude) as? Double ?? Double.nan
        self.weatherLongitude = defaults.object(forKey: Keys.weatherLongitude) as? Double ?? Double.nan

        if let savedToggles = defaults.stringArray(forKey: Keys.shownQuickToggles) {
            self.shownQuickToggles = Set(savedToggles.compactMap(QuickToggleKind.init(rawValue:)))
        } else {
            self.shownQuickToggles = [.wifi, .bluetooth, .darkMode, .focus]
        }
    }

    public static func defaultCityFromTimeZone() -> String {
        // e.g. "Europe/London" -> "London", "America/New_York" -> "New York"
        let tzID = TimeZone.current.identifier
        let rawCity = tzID.split(separator: "/").last.map(String.init) ?? "London"
        return rawCity.replacingOccurrences(of: "_", with: " ")
    }

    public func resolvedScreenshotFolder() -> URL {
        if !customScreenshotFolder.isEmpty {
            return URL(fileURLWithPath: (customScreenshotFolder as NSString).expandingTildeInPath)
        }
        if let appleLoc = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"),
           !appleLoc.isEmpty {
            return URL(fileURLWithPath: (appleLoc as NSString).expandingTildeInPath)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
    }
}
