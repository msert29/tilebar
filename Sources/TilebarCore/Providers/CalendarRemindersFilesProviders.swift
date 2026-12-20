import Foundation
import AppKit
import EventKit
import CoreServices

// MARK: - CalendarProvider (EventKit, on-demand permission)

public struct CalendarEventItem: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let isAllDay: Bool
    public let colorHex: String
    public let meetingURL: URL?
    public let location: String?
}

@MainActor
public final class CalendarProvider: ObservableObject {
    @Published public private(set) var state: ProviderLoadState<[CalendarEventItem]> = .loading

    private var store = EKEventStore()
    private var didResetAfterGrant = false
    private let throttle = ProviderThrottleController(minInterval: 60)
    private let permissions: PermissionService
    private var timer: Timer?

    private static let meetingURLRegex = try! NSRegularExpression(
        pattern: #"https?://(?:meet\.google\.com|[\w.-]*zoom\.us|teams\.microsoft\.com|[\w.-]*whereby\.com)/[^\s<>")']+"#,
        options: [.caseInsensitive]
    )

    public init(permissions: PermissionService? = nil) {
        self.permissions = permissions ?? .shared
    }

    public func subscribe(_ id: String) {
        if throttle.subscribe(id) {
            refreshNow()
            timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refreshNow() }
            }
        }
    }

    public func unsubscribe(_ id: String) {
        if throttle.unsubscribe(id) {
            timer?.invalidate()
            timer = nil
        }
    }

    public func setPaused(_ paused: Bool) {
        _ = throttle.setGloballyPaused(paused)
        if !throttle.isActive {
            timer?.invalidate()
            timer = nil
        } else {
            refreshNow()
        }
    }

    public func refreshNow() {
        let auth = EKEventStore.authorizationStatus(for: .event)
        let isGranted = (auth == .fullAccess || auth == .writeOnly) || permissions.status(for: .calendar).isGranted
        guard isGranted else {
            didResetAfterGrant = false
            state = .needsPermission(.calendar)
            return
        }

        if !didResetAfterGrant {
            store = EKEventStore()
            store.reset()
            didResetAfterGrant = true
        }

        let now = Date()
        let cal = Calendar.current
        let start = cal.startOfDay(for: now)
        let end = cal.date(byAdding: .day, value: 8, to: start) ?? now.addingTimeInterval(8 * 86400)
        let calendars = store.calendars(for: .event)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: calendars.isEmpty ? nil : calendars)
        let events = store.events(matching: predicate)
            .sorted { $0.startDate < $1.startDate }
            .map { ev in
                CalendarEventItem(
                    id: ev.eventIdentifier ?? UUID().uuidString,
                    title: ev.title ?? "Event",
                    startDate: ev.startDate,
                    endDate: ev.endDate,
                    isAllDay: ev.isAllDay,
                    colorHex: Self.hexFromCGColor(ev.calendar.cgColor),
                    meetingURL: Self.extractMeetingURL(from: ev),
                    location: ev.location
                )
            }
        state = .loaded(events, updatedAt: now)
    }

    public func todayEvents() -> [CalendarEventItem] {
        guard let all = state.value else { return [] }
        let cal = Calendar.current
        return all.filter { cal.isDateInToday($0.startDate) }
    }

    public func upcomingEvents(limit: Int = 3) -> [CalendarEventItem] {
        guard let all = state.value else { return [] }
        let now = Date()
        return Array(all.filter { $0.endDate >= now }.prefix(limit))
    }

    public func nextMeeting() -> CalendarEventItem? {
        guard let all = state.value else { return nil }
        let now = Date()
        return all.first { $0.endDate >= now && $0.meetingURL != nil }
            ?? all.first { $0.endDate >= now && !$0.isAllDay }
    }

    public static func extractMeetingURL(from event: EKEvent) -> URL? {
        if let url = event.url, isMeetingURL(url.absoluteString) { return url }
        let candidates = [event.location, event.notes].compactMap { $0 }.joined(separator: " ")
        let range = NSRange(candidates.startIndex..<candidates.endIndex, in: candidates)
        if let match = meetingURLRegex.firstMatch(in: candidates, range: range),
           let swiftRange = Range(match.range, in: candidates) {
            return URL(string: String(candidates[swiftRange]))
        }
        return nil
    }

    private static func isMeetingURL(_ str: String) -> Bool {
        let lower = str.lowercased()
        return lower.contains("meet.google.com") || lower.contains("zoom.us") || lower.contains("teams.microsoft.com")
    }

    private static func hexFromCGColor(_ cgColor: CGColor?) -> String {
        guard let cgColor,
              let rgb = NSColor(cgColor: cgColor)?.usingColorSpace(.sRGB) else {
            return "#0A84FF"
        }
        return String(
            format: "#%02X%02X%02X",
            Int(round(rgb.redComponent * 255)),
            Int(round(rgb.greenComponent * 255)),
            Int(round(rgb.blueComponent * 255))
        )
    }
}

// MARK: - RemindersProvider (EventKit with inline completion)

public struct ReminderItem: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let isCompleted: Bool
    public let dueDate: Date?
    public let listName: String
}

@MainActor
public final class RemindersProvider: ObservableObject {
    @Published public private(set) var state: ProviderLoadState<[ReminderItem]> = .loading

    private var store = EKEventStore()
    private var didResetAfterGrant = false
    private let throttle = ProviderThrottleController(minInterval: 45)
    private let permissions: PermissionService
    private var timer: Timer?

    public init(permissions: PermissionService? = nil) {
        self.permissions = permissions ?? .shared
    }

    public func subscribe(_ id: String) {
        if throttle.subscribe(id) {
            refreshNow()
            timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refreshNow() }
            }
        }
    }

    public func unsubscribe(_ id: String) {
        if throttle.unsubscribe(id) {
            timer?.invalidate()
            timer = nil
        }
    }

    public func setPaused(_ paused: Bool) {
        _ = throttle.setGloballyPaused(paused)
        if !throttle.isActive {
            timer?.invalidate()
            timer = nil
        } else {
            refreshNow()
        }
    }

    public func refreshNow() {
        let auth = EKEventStore.authorizationStatus(for: .reminder)
        let isGranted = (auth == .fullAccess || auth == .writeOnly) || permissions.status(for: .reminders).isGranted
        guard isGranted else {
            didResetAfterGrant = false
            state = .needsPermission(.reminders)
            return
        }

        if !didResetAfterGrant {
            store = EKEventStore()
            store.reset()
            didResetAfterGrant = true
        }

        let remCalendars = store.calendars(for: .reminder)
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: remCalendars.isEmpty ? nil : remCalendars)
        store.fetchReminders(matching: predicate) { [weak self] reminders in
            let mapped = (reminders ?? []).prefix(25).map { rem in
                ReminderItem(
                    id: rem.calendarItemIdentifier,
                    title: rem.title ?? "Reminder",
                    isCompleted: rem.isCompleted,
                    dueDate: rem.dueDateComponents?.date,
                    listName: rem.calendar.title
                )
            }
            Task { @MainActor in
                self?.state = .loaded(Array(mapped), updatedAt: Date())
            }
        }
    }

    public func toggleComplete(id: String) {
        guard permissions.status(for: .reminders).isGranted else { return }
        if let ekRem = store.calendarItem(withIdentifier: id) as? EKReminder {
            ekRem.isCompleted.toggle()
            try? store.save(ekRem, commit: true)
            refreshNow()
        }
    }

    public func addReminder(title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, permissions.status(for: .reminders).isGranted else { return }
        let rem = EKReminder(eventStore: store)
        rem.title = trimmed
        rem.calendar = store.defaultCalendarForNewReminders()
        try? store.save(rem, commit: true)
        refreshNow()
    }
}

// MARK: - FilesProvider (Downloads, Recents, Spotlight search via NSMetadataQuery)

public struct FileEntry: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    public let name: String
    public let modifiedAt: Date
    public let sizeBytes: Int64
    public let isDirectory: Bool
}

@MainActor
public final class FilesProvider: ObservableObject {
    @Published public private(set) var downloads: [FileEntry] = []
    @Published public private(set) var recentFiles: [FileEntry] = []
    @Published public private(set) var spotlightResults: [FileEntry] = []

    private let throttle = ProviderThrottleController(minInterval: 10)
    private var timer: Timer?
    private var metadataQuery: NSMetadataQuery?

    public init() {}

    public func subscribe(_ id: String) {
        if throttle.subscribe(id) {
            refreshNow()
            timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refreshNow() }
            }
        }
    }

    public func unsubscribe(_ id: String) {
        if throttle.unsubscribe(id) {
            timer?.invalidate()
            timer = nil
        }
    }

    public func setPaused(_ paused: Bool) {
        _ = throttle.setGloballyPaused(paused)
        if !throttle.isActive {
            timer?.invalidate()
            timer = nil
        } else {
            refreshNow()
        }
    }

    public func refreshNow() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let dlURL = home.appendingPathComponent("Downloads")
        let docsURL = home.appendingPathComponent("Documents")
        let desktopURL = home.appendingPathComponent("Desktop")

        DispatchQueue.global(qos: .utility).async {
            let dl = Self.listFiles(in: dlURL, limit: 20)
            let combined = (Self.listFiles(in: desktopURL, limit: 10) + Self.listFiles(in: docsURL, limit: 10) + dl)
                .sorted { $0.modifiedAt > $1.modifiedAt }
            let recents = Array(combined.prefix(15))
            Task { @MainActor in
                self.downloads = dl
                self.recentFiles = recents
            }
        }
    }

    public nonisolated static func listFiles(in folder: URL, limit: Int = 30) -> [FileEntry] {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let entries: [FileEntry] = urls.compactMap { url in
            let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isDirectoryKey])
            return FileEntry(
                url: url,
                name: url.lastPathComponent,
                modifiedAt: vals?.contentModificationDate ?? .distantPast,
                sizeBytes: Int64(vals?.fileSize ?? 0),
                isDirectory: vals?.isDirectory ?? false
            )
        }
        return Array(entries.sorted { $0.modifiedAt > $1.modifiedAt }.prefix(limit))
    }

    public func runSpotlightSearch(query: String) {
        metadataQuery?.stop()
        metadataQuery = nil

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            spotlightResults = []
            return
        }

        let mq = NSMetadataQuery()
        mq.searchScopes = [NSMetadataQueryUserHomeScope]
        mq.predicate = NSPredicate(format: "kMDItemFSName CONTAINS[cd] %@", trimmed)
        mq.sortDescriptors = [NSSortDescriptor(key: kMDItemContentModificationDate as String, ascending: false)]

        NotificationCenter.default.addObserver(
            forName: .NSMetadataQueryDidFinishGathering,
            object: mq,
            queue: .main
        ) { [weak self] _ in
            mq.disableUpdates()
            var items: [FileEntry] = []
            for idx in 0..<min(mq.resultCount, 20) {
                if let mdItem = mq.result(at: idx) as? NSMetadataItem,
                   let path = mdItem.value(forAttribute: kMDItemPath as String) as? String {
                    let url = URL(fileURLWithPath: path)
                    let mod = (mdItem.value(forAttribute: kMDItemContentModificationDate as String) as? Date) ?? Date()
                    let size = (mdItem.value(forAttribute: kMDItemFSSize as String) as? NSNumber)?.int64Value ?? 0
                    items.append(FileEntry(url: url, name: url.lastPathComponent, modifiedAt: mod, sizeBytes: size, isDirectory: false))
                }
            }
            mq.stop()
            Task { @MainActor in
                self?.spotlightResults = items
            }
        }
        metadataQuery = mq
        mq.start()
    }
}

// MARK: - ScreenshotProvider (watches macOS screenshot folder)

@MainActor
public final class ScreenshotProvider: ObservableObject {
    @Published public private(set) var recentScreenshots: [FileEntry] = []

    private let throttle = ProviderThrottleController(minInterval: 5)
    private var timer: Timer?
    private let preferences: TilebarPreferences

    public init(preferences: TilebarPreferences? = nil) {
        self.preferences = preferences ?? .shared
    }

    public func subscribe(_ id: String) {
        if throttle.subscribe(id) {
            refreshNow()
            timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refreshNow() }
            }
        }
    }

    public func unsubscribe(_ id: String) {
        if throttle.unsubscribe(id) {
            timer?.invalidate()
            timer = nil
        }
    }

    public func setPaused(_ paused: Bool) {
        _ = throttle.setGloballyPaused(paused)
        if !throttle.isActive {
            timer?.invalidate()
            timer = nil
        } else {
            refreshNow()
        }
    }

    public func refreshNow() {
        let folder = preferences.resolvedScreenshotFolder()
        DispatchQueue.global(qos: .utility).async {
            let exts: Set<String> = ["png", "jpg", "jpeg", "heic"]
            let all = FilesProvider.listFiles(in: folder, limit: 40)
            let filtered = all.filter { entry in
                let ext = entry.url.pathExtension.lowercased()
                guard exts.contains(ext) else { return false }
                let lower = entry.name.lowercased()
                return lower.contains("screenshot") || lower.contains("screen shot") ||
                    getxattr(entry.url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) > 0
            }
            Task { @MainActor in
                self.recentScreenshots = Array(filtered.prefix(12))
            }
        }
    }

    public func capture(mode: ScreenshotCaptureMode) {
        let folder = preferences.resolvedScreenshotFolder()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let outURL = folder.appendingPathComponent("Screenshot \(formatter.string(from: Date())).png")

        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            switch mode {
            case .region: process.arguments = ["-i", outURL.path]
            case .window: process.arguments = ["-i", "-W", outURL.path]
            case .screen: process.arguments = [outURL.path]
            }
            try? process.run()
            process.waitUntilExit()
            Task { @MainActor in
                self.refreshNow()
            }
        }
    }
}

public enum ScreenshotCaptureMode: String, Sendable {
    case window
    case region
    case screen
}
