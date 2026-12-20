import Foundation
import CoreGraphics

// MARK: - TileSize & Categories

public enum TileSize: String, Codable, CaseIterable, Hashable, Sendable {
    case s1 = "1x"
    case s2 = "2x"
    case s3 = "3x"

    public var units: Int {
        switch self {
        case .s1: return 1
        case .s2: return 2
        case .s3: return 3
        }
    }

    public var displayName: String { rawValue }
}

public enum WidgetCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case all = "All Widgets"
    case apps = "Apps"
    case folders = "Folders"
    case social = "Social"
    case finance = "Finance"
    case commerce = "Commerce"
    case stocks = "Stocks"
    case crypto = "Crypto"
    case analytics = "Analytics"
    case clocks = "Clocks"
    case calendar = "Calendar"
    case reminders = "Reminders"
    case tasks = "Tasks"
    case media = "Media"
    case photos = "Photos"
    case system = "System"
    case weather = "Weather"
    case mail = "Mail"
    case notes = "Notes"
    case developer = "Developer"

    public var symbolName: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .apps: return "app.badge"
        case .folders: return "folder"
        case .social: return "person.2"
        case .finance: return "dollarsign.circle"
        case .commerce: return "cart"
        case .stocks: return "chart.line.uptrend.xyaxis"
        case .crypto: return "bitcoinsign.circle"
        case .analytics: return "chart.bar.xaxis"
        case .clocks: return "clock"
        case .calendar: return "calendar"
        case .reminders: return "checklist"
        case .tasks: return "checkmark.circle"
        case .media: return "music.note"
        case .photos: return "photo"
        case .system: return "cpu"
        case .weather: return "cloud.sun"
        case .mail: return "envelope"
        case .notes: return "note.text"
        case .developer: return "chevron.left.forwardslash.chevron.right"
        }
    }
}

// MARK: - Permissions

public enum Permission: String, Codable, CaseIterable, Hashable, Sendable {
    case accessibility
    case screenRecording
    case calendar
    case reminders
    case contacts
    case photos
    case microphone
    case automation
    case location

    public var displayName: String {
        switch self {
        case .accessibility: return "Accessibility"
        case .screenRecording: return "Screen Recording"
        case .calendar: return "Calendar"
        case .reminders: return "Reminders"
        case .contacts: return "Contacts"
        case .photos: return "Photos"
        case .microphone: return "Microphone"
        case .automation: return "Automation"
        case .location: return "Location"
        }
    }

    public var symbolName: String {
        switch self {
        case .accessibility: return "figure.roll"
        case .screenRecording: return "rectangle.dashed.badge.record"
        case .calendar: return "calendar"
        case .reminders: return "list.bullet.rectangle"
        case .contacts: return "person.crop.circle"
        case .photos: return "photo.on.rectangle"
        case .microphone: return "mic.fill"
        case .automation: return "gearshape.2"
        case .location: return "location.fill"
        }
    }

    public var explanation: String {
        switch self {
        case .accessibility:
            return "Window previews in App Switcher, keyboard lock, and global dock navigation."
        case .screenRecording:
            return "Live window thumbnails in App Switcher and interactive Screenshot Capture."
        case .calendar:
            return "Displays today's schedule, next event, week strip, and meeting join links."
        case .reminders:
            return "Shows and completes reminders inline from the dock."
        case .contacts:
            return "Enriches meeting attendees and contact shortcuts."
        case .photos:
            return "Shows your most recent photo from the system Photos library."
        case .microphone:
            return "Records Voice Memos with live audio level metering and controls Mic Mute."
        case .automation:
            return "Controls Music, Spotify, Dark Mode, and reads unread Mail counts."
        case .location:
            return "Automatically detects your local city for Weather widgets."
        }
    }

    public var usedByWidgetsSummary: String {
        switch self {
        case .accessibility: return "App Switcher, Quick Toggles"
        case .screenRecording: return "App Switcher, Screenshot Capture"
        case .calendar: return "Today, Next Event, Agenda, Week Strip, Meetings"
        case .reminders: return "Reminders & Todos"
        case .contacts: return "Next Meeting, Meeting Center"
        case .photos: return "Recent Photo"
        case .microphone: return "Voice Memo, Mic Mute, Meeting Center"
        case .automation: return "Now Playing, Quick Toggles, Mail Unread"
        case .location: return "Weather, Forecast, Hourly, Wind, Sunrise & Sunset"
        }
    }

    public var systemSettingsURL: URL? {
        let base = "x-apple.systempreferences:com.apple.preference.security?"
        let suffix: String
        switch self {
        case .accessibility: suffix = "Privacy_Accessibility"
        case .screenRecording: suffix = "Privacy_ScreenCapture"
        case .calendar: suffix = "Privacy_Calendars"
        case .reminders: suffix = "Privacy_Reminders"
        case .contacts: suffix = "Privacy_Contacts"
        case .photos: suffix = "Privacy_Photos"
        case .microphone: suffix = "Privacy_Microphone"
        case .automation: suffix = "Privacy_Automation"
        case .location: suffix = "Privacy_LocationServices"
        }
        return URL(string: base + suffix)
    }
}

public enum PermissionStatus: String, Codable, Equatable, Sendable {
    case notDetermined
    case granted
    case denied
    case restricted

    public var isGranted: Bool { self == .granted }

    public var displayLabel: String {
        switch self {
        case .notDetermined: return "Not Requested"
        case .granted: return "Allowed"
        case .denied: return "Denied"
        case .restricted: return "Restricted"
        }
    }
}

// MARK: - Window & Appearance Settings Models

public enum DockPosition: String, Codable, CaseIterable, Hashable, Sendable {
    case bottom
    case top
    case floating

    public var displayName: String {
        switch self {
        case .bottom: return "Bottom"
        case .top: return "Top"
        case .floating: return "Floating"
        }
    }

    public var subtitle: String {
        switch self {
        case .bottom: return "Centered above macOS Dock"
        case .top: return "Tucked below the menu bar"
        case .floating: return "Drag freely on any display"
        }
    }

    public var symbolName: String {
        switch self {
        case .bottom: return "dock.rectangle"
        case .top: return "menubar.dock.rectangle.badge.record"
        case .floating: return "macwindow.on.rectangle"
        }
    }
}

public enum DockHorizontalAlignment: String, Codable, CaseIterable, Hashable, Sendable {
    case left
    case center
    case right

    public var displayName: String {
        switch self {
        case .left: return "Left"
        case .center: return "Center"
        case .right: return "Right"
        }
    }

    public var symbolName: String {
        switch self {
        case .left: return "align.horizontal.left"
        case .center: return "align.horizontal.center"
        case .right: return "align.horizontal.right"
        }
    }
}

public enum SystemDockEdge: String, Equatable, Sendable {
    case left
    case right
    case bottom
    case hidden
}

public enum DisplaySelectionMode: String, Codable, CaseIterable, Hashable, Sendable {
    case main
    case cursor
    case all
    case specific

    public var displayName: String {
        switch self {
        case .main: return "Main display"
        case .cursor: return "Display with cursor"
        case .all: return "All displays"
        case .specific: return "Specific display"
        }
    }
}

public enum DockWindowLevel: String, Codable, CaseIterable, Hashable, Sendable {
    case statusBar
    case floating

    public var displayName: String {
        switch self {
        case .statusBar: return "Above all windows (Status Bar)"
        case .floating: return "Floating panel"
        }
    }
}

public enum DockStyle: String, Codable, CaseIterable, Hashable, Sendable {
    case glass
    case solid
    case tinted

    public var displayName: String { rawValue.capitalized }
}

public enum TileSizePreset: String, Codable, CaseIterable, Hashable, Sendable {
    case compact
    case regular
    case large

    public var displayName: String { rawValue.capitalized }

    public var tileHeight: CGFloat {
        switch self {
        case .compact: return 64
        case .regular: return 88
        case .large: return 104
        }
    }
}

public enum CornerStyle: String, Codable, CaseIterable, Hashable, Sendable {
    case rounded
    case pill
    case sharp

    public var displayName: String { rawValue.capitalized }

    public var dockRadius: CGFloat {
        switch self {
        case .rounded: return 22
        case .pill: return 32
        case .sharp: return 10
        }
    }

    public var tileRadius: CGFloat {
        switch self {
        case .rounded: return 16
        case .pill: return 24
        case .sharp: return 6
        }
    }
}

public enum AccentPreset: String, Codable, CaseIterable, Hashable, Sendable {
    case oceanBlue = "Ocean Blue"
    case ultraviolet = "Ultraviolet"
    case solarAmber = "Solar Amber"

    public var hex: String {
        switch self {
        case .oceanBlue: return "#0A84FF"
        case .ultraviolet: return "#BF5AF2"
        case .solarAmber: return "#FF9F0A"
        }
    }
}

public enum TemperatureUnit: String, Codable, CaseIterable, Sendable {
    case celsius = "°C"
    case fahrenheit = "°F"
}

public enum SpeedUnit: String, Codable, CaseIterable, Sendable {
    case kmh = "km/h"
    case mph = "mph"
}

// MARK: - Quick Toggles

public enum QuickToggleKind: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case wifi
    case bluetooth
    case darkMode
    case focus
    case keyboardLock
    case lockScreen
    case sleep

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .wifi: return "Wi-Fi"
        case .bluetooth: return "Bluetooth"
        case .darkMode: return "Dark Mode"
        case .focus: return "Focus"
        case .keyboardLock: return "Keyboard Lock"
        case .lockScreen: return "Lock Screen"
        case .sleep: return "Sleep"
        }
    }

    public var symbolName: String {
        switch self {
        case .wifi: return "wifi"
        case .bluetooth: return "dot.radiowaves.left.and.right"
        case .darkMode: return "moon.stars.fill"
        case .focus: return "moon.fill"
        case .keyboardLock: return "keyboard.badge.ellipsis"
        case .lockScreen: return "lock.fill"
        case .sleep: return "powersleep"
        }
    }
}

// MARK: - Connected Service Keys

public enum ConnectedService: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case stripe = "Stripe"
    case polar = "Polar"
    case dodoPayments = "Dodo Payments"
    case shopify = "Shopify"
    case plausible = "Plausible"
    case dataFast = "DataFast"
    case xTwitter = "X"
    case tiktok = "TikTok"
    case youtube = "YouTube"
    case resend = "Resend"
    case dub = "Dub"
    case github = "GitHub"
    case jira = "Jira"
    case linear = "Linear"
    case supabase = "Supabase"

    public var id: String { rawValue }

    public var keychainAccount: String { "tilebar.token.\(rawValue.lowercased().replacingOccurrences(of: " ", with: "_"))" }

    public var badgeText: String {
        switch self {
        case .stripe: return "S"
        case .polar: return "P"
        case .dodoPayments: return "D"
        case .shopify: return "Sh"
        case .plausible: return "Pl"
        case .dataFast: return "DF"
        case .xTwitter: return "X"
        case .tiktok: return "TT"
        case .youtube: return "YT"
        case .resend: return "Re"
        case .dub: return "Db"
        case .github: return "GH"
        case .jira: return "Jr"
        case .linear: return "Ln"
        case .supabase: return "Sb"
        }
    }

    public var symbolName: String {
        switch self {
        case .stripe, .polar, .dodoPayments: return "creditcard.fill"
        case .shopify: return "bag.fill"
        case .plausible, .dataFast: return "chart.bar.fill"
        case .xTwitter, .tiktok, .youtube: return "person.2.fill"
        case .resend: return "paperplane.fill"
        case .dub: return "link"
        case .github: return "chevron.left.forwardslash.chevron.right"
        case .jira: return "checklist.checked"
        case .linear: return "square.stack.3d.up.fill"
        case .supabase: return "bolt.fill"
        }
    }

    public var tokenPlaceholder: String {
        switch self {
        case .stripe: return "rk_live_..."
        case .github: return "ghp_... or OAuth token"
        case .jira: return "ATATT3x... Atlassian token"
        case .linear: return "lin_api_..."
        case .resend: return "re_..."
        case .dub: return "dub_..."
        default: return "API token"
        }
    }
}

// MARK: - Widget Instance & Profile Schema

public struct WidgetConfigPayload: Codable, Equatable, Hashable, Sendable {
    public var stringValues: [String: String]
    public var intValues: [String: Int]
    public var boolValues: [String: Bool]
    public var stringListValues: [String: [String]]

    public init(
        stringValues: [String: String] = [:],
        intValues: [String: Int] = [:],
        boolValues: [String: Bool] = [:],
        stringListValues: [String: [String]] = [:]
    ) {
        self.stringValues = stringValues
        self.intValues = intValues
        self.boolValues = boolValues
        self.stringListValues = stringListValues
    }

    public func string(_ key: String, default fallback: String = "") -> String {
        stringValues[key] ?? fallback
    }

    public func int(_ key: String, default fallback: Int = 0) -> Int {
        intValues[key] ?? fallback
    }

    public func bool(_ key: String, default fallback: Bool = false) -> Bool {
        boolValues[key] ?? fallback
    }

    public func list(_ key: String, default fallback: [String] = []) -> [String] {
        stringListValues[key] ?? fallback
    }
}

public struct WidgetInstance: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var kind: String // e.g. "weather.today", "separator"
    public var size: TileSize
    public var config: WidgetConfigPayload
    public var isSeparator: Bool

    public init(
        id: UUID = UUID(),
        kind: String,
        size: TileSize = .s1,
        config: WidgetConfigPayload = WidgetConfigPayload(),
        isSeparator: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.size = size
        self.config = config
        self.isSeparator = isSeparator
    }

    public static func separator() -> WidgetInstance {
        WidgetInstance(kind: "system.separator", size: .s1, isSeparator: true)
    }
}

public struct ProfileAutoSwitchRule: Codable, Equatable, Hashable, Sendable {
    public var focusModeName: String?
    public var displayNameContains: String?

    public init(focusModeName: String? = nil, displayNameContains: String? = nil) {
        self.focusModeName = focusModeName
        self.displayNameContains = displayNameContains
    }
}

public struct DockProfile: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var widgets: [WidgetInstance]
    public var wallpaperID: String?
    public var autoSwitchRule: ProfileAutoSwitchRule?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        widgets: [WidgetInstance],
        wallpaperID: String? = nil,
        autoSwitchRule: ProfileAutoSwitchRule? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.widgets = widgets
        self.wallpaperID = wallpaperID
        self.autoSwitchRule = autoSwitchRule
        self.createdAt = createdAt
    }
}

public struct SavedPoint: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

/// Versioned workspace JSON schema persisted atomically to `~/Library/Application Support/Tilebar/workspace.json`.
public struct TilebarWorkspaceData: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 2

    public var schemaVersion: Int
    public var activeProfileID: UUID
    public var profiles: [DockProfile]
    public var floatingPositionsByDisplay: [String: SavedPoint]
    public var customWallpaperFolders: [String]

    public init(
        schemaVersion: Int = TilebarWorkspaceData.currentSchemaVersion,
        activeProfileID: UUID,
        profiles: [DockProfile],
        floatingPositionsByDisplay: [String: SavedPoint] = [:],
        customWallpaperFolders: [String] = []
    ) {
        self.schemaVersion = schemaVersion
        self.activeProfileID = activeProfileID
        self.profiles = profiles
        self.floatingPositionsByDisplay = floatingPositionsByDisplay
        self.customWallpaperFolders = customWallpaperFolders
    }
}

/// Legacy v1 schema supported for forward migration tests and upgrades.
public struct TilebarWorkspaceDataV1: Codable, Sendable {
    public var schemaVersion: Int
    public var activeProfileID: UUID
    public var profiles: [DockProfile]
    public var floatingOriginX: Double?
    public var floatingOriginY: Double?

    public init(
        schemaVersion: Int = 1,
        activeProfileID: UUID,
        profiles: [DockProfile],
        floatingOriginX: Double? = nil,
        floatingOriginY: Double? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.activeProfileID = activeProfileID
        self.profiles = profiles
        self.floatingOriginX = floatingOriginX
        self.floatingOriginY = floatingOriginY
    }
}
