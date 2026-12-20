import Foundation

/// Atomic, versioned JSON persistence for dock layouts, profiles, and floating positions in
/// `~/Library/Application Support/Tilebar/workspace.json`, with automatic schema migration.
public final class ProfileStore {
    public let baseDirectory: URL
    public let workspaceFileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public static var defaultBaseDirectory: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("Tilebar", isDirectory: true)
    }

    public init(baseDirectory: URL = ProfileStore.defaultBaseDirectory) throws {
        self.baseDirectory = baseDirectory
        self.workspaceFileURL = baseDirectory.appendingPathComponent("workspace.json")
        try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)

        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec
    }

    public func loadWorkspace() -> TilebarWorkspaceData {
        guard let data = try? Data(contentsOf: workspaceFileURL) else {
            let defaults = Self.defaultStarterWorkspace()
            try? saveWorkspace(defaults)
            return defaults
        }

        if let migrated = try? decodeAndMigrate(data: data) {
            // Persist upgraded schema cleanly if migrated from an older version
            if let rawVersion = Self.peekSchemaVersion(in: data),
               rawVersion < TilebarWorkspaceData.currentSchemaVersion {
                try? saveWorkspace(migrated)
            }
            return migrated
        }

        return Self.defaultStarterWorkspace()
    }

    public func saveWorkspace(_ workspace: TilebarWorkspaceData) throws {
        var normalized = workspace
        normalized.schemaVersion = TilebarWorkspaceData.currentSchemaVersion
        let data = try encoder.encode(normalized)
        try data.write(to: workspaceFileURL, options: .atomic)
    }

    public func decodeAndMigrate(data: Data) throws -> TilebarWorkspaceData {
        let version = Self.peekSchemaVersion(in: data) ?? 1
        if version >= 2 {
            var current = try decoder.decode(TilebarWorkspaceData.self, from: data)
            if current.profiles.isEmpty {
                current = Self.defaultStarterWorkspace()
            }
            if !current.profiles.contains(where: { $0.id == current.activeProfileID }),
               let first = current.profiles.first {
                current.activeProfileID = first.id
            }
            return current
        }

        // Migrate v1 -> v2 (converts single floatingOriginX/Y into per-display map)
        let v1 = try decoder.decode(TilebarWorkspaceDataV1.self, from: data)
        var floatingMap: [String: SavedPoint] = [:]
        if let x = v1.floatingOriginX, let y = v1.floatingOriginY {
            floatingMap["main"] = SavedPoint(x: x, y: y)
        }
        let profiles = v1.profiles.isEmpty ? Self.defaultStarterWorkspace().profiles : v1.profiles
        let activeID = profiles.contains(where: { $0.id == v1.activeProfileID })
            ? v1.activeProfileID
            : (profiles.first?.id ?? UUID())

        return TilebarWorkspaceData(
            schemaVersion: TilebarWorkspaceData.currentSchemaVersion,
            activeProfileID: activeID,
            profiles: profiles,
            floatingPositionsByDisplay: floatingMap,
            customWallpaperFolders: []
        )
    }

    public func exportProfileJSON(_ profile: DockProfile) throws -> Data {
        try encoder.encode(profile)
    }

    public func importProfileJSON(_ data: Data) throws -> DockProfile {
        var profile = try decoder.decode(DockProfile.self, from: data)
        // Re-mint ID on import so duplicate imports don't collide
        profile.id = UUID()
        return profile
    }

    private static func peekSchemaVersion(in data: Data) -> Int? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj["schemaVersion"] as? Int
    }

    // MARK: - Starter Profiles (Daily, Developer, Founder)

    public static func defaultStarterWorkspace() -> TilebarWorkspaceData {
        let daily = starterDailyProfile()
        let founder = starterFounderProfile()
        let developer = starterDeveloperProfile()
        return TilebarWorkspaceData(
            activeProfileID: daily.id,
            profiles: [daily, founder, developer]
        )
    }

    public static func starterDailyProfile() -> DockProfile {
        DockProfile(
            name: "Daily",
            widgets: [
                WidgetInstance(kind: "clock.timeDate", size: .s2),
                WidgetInstance(kind: "weather.today", size: .s2),
                WidgetInstance(kind: "calendar.todayAgenda", size: .s2),
                WidgetInstance(kind: "media.nowPlaying", size: .s2),
                WidgetInstance.separator(),
                WidgetInstance(kind: "system.battery", size: .s1),
                WidgetInstance(kind: "system.quickToggles", size: .s2),
                WidgetInstance(kind: "clock.drinkWater", size: .s1),
                WidgetInstance(kind: "apps.downloads", size: .s1)
            ],
            wallpaperID: "gradient-01"
        )
    }

    public static func starterDeveloperProfile() -> DockProfile {
        DockProfile(
            name: "Developer",
            widgets: [
                WidgetInstance(kind: "clock.flip", size: .s2),
                WidgetInstance(kind: "dev.github", size: .s3),
                WidgetInstance(kind: "dev.jira", size: .s3),
                WidgetInstance.separator(),
                WidgetInstance(kind: "system.cpu", size: .s2),
                WidgetInstance(kind: "system.ram", size: .s1),
                WidgetInstance(kind: "system.network", size: .s2),
                WidgetInstance(kind: "clock.pomodoro", size: .s2)
            ],
            wallpaperID: "dark-01"
        )
    }

    public static func starterFounderProfile() -> DockProfile {
        DockProfile(
            name: "Founder",
            widgets: [
                WidgetInstance(kind: "commerce.stripe", size: .s2),
                WidgetInstance(kind: "analytics.plausible", size: .s2),
                WidgetInstance(kind: "social.x", size: .s1),
                WidgetInstance(kind: "finance.stocksSingle", size: .s2),
                WidgetInstance.separator(),
                WidgetInstance(kind: "calendar.nextMeeting", size: .s2),
                WidgetInstance(kind: "reminders.todos", size: .s2),
                WidgetInstance(kind: "clock.worldClock", size: .s2)
            ],
            wallpaperID: "dark-02"
        )
    }
}
