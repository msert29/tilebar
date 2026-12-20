import Foundation
import TilebarCore

/// Complete catalog of every widget specified in Section 5, grouped by all 20 gallery sidebar categories.
public enum WidgetCatalogRegistry {
    public static let allDescriptors: [WidgetDescriptor] = [
        // MARK: Apps & Files
        WidgetDescriptor(kind: "apps.pinnedApp", displayName: "Pinned App", category: .apps, symbolName: "app.badge", supportedSizes: [.s1], defaultSize: .s1, keywords: ["launcher", "shortcut", "dock"]),
        WidgetDescriptor(kind: "apps.appFolder", displayName: "App Folder", category: .apps, symbolName: "square.grid.2x2.fill", supportedSizes: [.s1], defaultSize: .s1, keywords: ["group", "apps"], hasPopover: true),
        WidgetDescriptor(kind: "apps.appSwitcher", displayName: "App Switcher", category: .apps, symbolName: "macwindow.on.rectangle", supportedSizes: [.s2, .s3], defaultSize: .s2, requiredPermissions: [.accessibility, .screenRecording], keywords: ["windows", "mission control"], hasPopover: true),
        WidgetDescriptor(kind: "apps.folder", displayName: "Folder", category: .folders, symbolName: "folder.fill", supportedSizes: [.s1, .s2], defaultSize: .s1, keywords: ["applications", "desktop", "documents", "pictures"], hasPopover: true),
        WidgetDescriptor(kind: "apps.bookmarks", displayName: "Bookmarks", category: .folders, symbolName: "bookmark.fill", supportedSizes: [.s1, .s2], defaultSize: .s1, keywords: ["links", "urls", "favorites"], hasPopover: true),
        WidgetDescriptor(kind: "apps.fileShelf", displayName: "File Shelf", category: .folders, symbolName: "tray.and.arrow.down.fill", supportedSizes: [.s1, .s2], defaultSize: .s1, keywords: ["drop", "drag", "hold"], hasPopover: true),
        WidgetDescriptor(kind: "apps.recentFiles", displayName: "Recent Files", category: .folders, symbolName: "clock.arrow.circlepath", supportedSizes: [.s1, .s2], defaultSize: .s2, keywords: ["documents", "history"], hasPopover: true),
        WidgetDescriptor(kind: "apps.downloads", displayName: "Downloads", category: .folders, symbolName: "arrow.down.circle.fill", supportedSizes: [.s1, .s2], defaultSize: .s1, keywords: ["files", "latest"], hasPopover: true),
        WidgetDescriptor(kind: "apps.finderSearch", displayName: "Finder Search", category: .folders, symbolName: "magnifyingglass", supportedSizes: [.s2, .s3], defaultSize: .s2, keywords: ["spotlight", "find files"], hasPopover: true, requiresKeyboardFocus: true),
        WidgetDescriptor(kind: "apps.webSearch", displayName: "Web Search", category: .apps, symbolName: "globe", supportedSizes: [.s2, .s3], defaultSize: .s2, keywords: ["browser", "google", "search"], requiresKeyboardFocus: true),
        WidgetDescriptor(kind: "apps.airDrop", displayName: "AirDrop", category: .folders, symbolName: "airplayaudio", supportedSizes: [.s1], defaultSize: .s1, keywords: ["share", "send", "drop"]),

        // MARK: Clocks & Time
        WidgetDescriptor(kind: "clock.time", displayName: "Time", category: .clocks, symbolName: "clock.fill", supportedSizes: [.s1, .s2], defaultSize: .s1, keywords: ["digital", "hours"]),
        WidgetDescriptor(kind: "clock.timeSeconds", displayName: "Time + Seconds", category: .clocks, symbolName: "clock.badge.checkmark", supportedSizes: [.s2], defaultSize: .s2, keywords: ["digital", "seconds"]),
        WidgetDescriptor(kind: "clock.timeDate", displayName: "Time & Date", category: .clocks, symbolName: "calendar.badge.clock", supportedSizes: [.s2], defaultSize: .s2, keywords: ["today", "clock"]),
        WidgetDescriptor(kind: "clock.flip", displayName: "Flip Clock", category: .clocks, symbolName: "rectangle.split.2x1.fill", supportedSizes: [.s2, .s3], defaultSize: .s2, keywords: ["split-flap", "retro"]),
        WidgetDescriptor(kind: "clock.analogMinimal", displayName: "Analog Minimal", category: .clocks, symbolName: "clock", supportedSizes: [.s1], defaultSize: .s1, keywords: ["watch", "hands"]),
        WidgetDescriptor(kind: "clock.analogClassic", displayName: "Analog Classic", category: .clocks, symbolName: "clock.circle", supportedSizes: [.s1], defaultSize: .s1, keywords: ["watch", "white"]),
        WidgetDescriptor(kind: "clock.analogClassicDark", displayName: "Analog Classic Dark", category: .clocks, symbolName: "clock.circle.fill", supportedSizes: [.s1], defaultSize: .s1, keywords: ["watch", "dark"]),
        WidgetDescriptor(kind: "clock.worldClock", displayName: "World Clock", category: .clocks, symbolName: "globe.americas.fill", supportedSizes: [.s2, .s3], defaultSize: .s2, keywords: ["cities", "timezone", "offsets"]),
        WidgetDescriptor(kind: "clock.worldTime", displayName: "World Time", category: .clocks, symbolName: "clock.arrow.2.circlepath", supportedSizes: [.s1, .s2], defaultSize: .s1, keywords: ["timezone"]),
        WidgetDescriptor(kind: "clock.todayWeather", displayName: "Today", category: .clocks, symbolName: "sun.max.fill", supportedSizes: [.s2], defaultSize: .s2, keywords: ["date", "weather"]),
        WidgetDescriptor(kind: "clock.date", displayName: "Date", category: .clocks, symbolName: "calendar", supportedSizes: [.s1], defaultSize: .s1, keywords: ["month", "day"]),
        WidgetDescriptor(kind: "clock.dayNumber", displayName: "Day Number", category: .clocks, symbolName: "number.square.fill", supportedSizes: [.s1], defaultSize: .s1, keywords: ["day of year"]),
        WidgetDescriptor(kind: "clock.stopwatch", displayName: "Stopwatch", category: .clocks, symbolName: "stopwatch.fill", supportedSizes: [.s1, .s2], defaultSize: .s2, keywords: ["lap", "timer"]),
        WidgetDescriptor(kind: "clock.timer", displayName: "Timer", category: .clocks, symbolName: "timer", supportedSizes: [.s1, .s2], defaultSize: .s2, keywords: ["countdown"]),
        WidgetDescriptor(kind: "clock.pomodoro", displayName: "Pomodoro", category: .tasks, symbolName: "flame.fill", supportedSizes: [.s1, .s2], defaultSize: .s2, keywords: ["focus", "session", "work"]),
        WidgetDescriptor(kind: "clock.posture", displayName: "Posture Reminder", category: .tasks, symbolName: "figure.stand", supportedSizes: [.s1, .s2], defaultSize: .s1, keywords: ["health", "stretch", "purple"]),
        WidgetDescriptor(kind: "clock.drinkWater", displayName: "Drink Water", category: .tasks, symbolName: "drop.fill", supportedSizes: [.s1], defaultSize: .s1, keywords: ["hydration", "water", "reminder"]),

        // MARK: Calendar & Tasks
        WidgetDescriptor(kind: "calendar.today", displayName: "Calendar Today", category: .calendar, symbolName: "calendar", supportedSizes: [.s1, .s2], defaultSize: .s1, requiredPermissions: [.calendar], keywords: ["events"], hasPopover: true),
        WidgetDescriptor(kind: "calendar.nextEvent", displayName: "Next Event", category: .calendar, symbolName: "calendar.badge.exclamationmark", supportedSizes: [.s2], defaultSize: .s2, requiredPermissions: [.calendar], keywords: ["upcoming"], hasPopover: true),
        WidgetDescriptor(kind: "calendar.next3Events", displayName: "Next 3 Events", category: .calendar, symbolName: "list.bullet.indent", supportedSizes: [.s2, .s3], defaultSize: .s2, requiredPermissions: [.calendar], keywords: ["schedule", "dots"], hasPopover: true),
        WidgetDescriptor(kind: "calendar.todayAgenda", displayName: "Today Agenda", category: .calendar, symbolName: "calendar.day.timeline.left", supportedSizes: [.s2, .s3], defaultSize: .s2, requiredPermissions: [.calendar], keywords: ["schedule", "agenda"], hasPopover: true),
        WidgetDescriptor(kind: "calendar.weekStrip", displayName: "Week Strip", category: .calendar, symbolName: "calendar.badge.plus", supportedSizes: [.s2, .s3], defaultSize: .s2, requiredPermissions: [.calendar], keywords: ["week", "dots"], hasPopover: true),
        WidgetDescriptor(kind: "calendar.sevenDaysWeather", displayName: "7 Days + Weather", category: .calendar, symbolName: "cloud.sun.fill", supportedSizes: [.s3], defaultSize: .s3, keywords: ["forecast", "week"]),
        WidgetDescriptor(kind: "calendar.monthProgress", displayName: "Month Progress", category: .calendar, symbolName: "circle.grid.3x3.fill", supportedSizes: [.s1, .s2], defaultSize: .s1, keywords: ["dots", "percent"]),
        WidgetDescriptor(kind: "calendar.dayProgress", displayName: "Day Progress", category: .calendar, symbolName: "sun.horizon.fill", supportedSizes: [.s1, .s2], defaultSize: .s1, keywords: ["dots", "percent"]),
        WidgetDescriptor(kind: "calendar.yearProgress", displayName: "Year Progress", category: .calendar, symbolName: "chart.dots.scatter", supportedSizes: [.s2], defaultSize: .s2, keywords: ["dots", "percent"]),
        WidgetDescriptor(kind: "calendar.nextMeeting", displayName: "Next Meeting", category: .calendar, symbolName: "video.fill", supportedSizes: [.s2], defaultSize: .s2, requiredPermissions: [.calendar], keywords: ["meet", "zoom", "teams", "join"]),
        WidgetDescriptor(kind: "calendar.meetingCenter", displayName: "Meeting Center", category: .calendar, symbolName: "person.3.fill", supportedSizes: [.s2, .s3], defaultSize: .s3, requiredPermissions: [.calendar], keywords: ["mic", "camera", "join"]),
        WidgetDescriptor(kind: "reminders.todos", displayName: "Reminders & Todos", category: .reminders, symbolName: "checklist", supportedSizes: [.s2, .s3], defaultSize: .s2, requiredPermissions: [.reminders], keywords: ["tasks", "check"], hasPopover: true),
        WidgetDescriptor(kind: "notes.quickNotes", displayName: "Quick Notes", category: .notes, symbolName: "note.text", supportedSizes: [.s2, .s3], defaultSize: .s2, keywords: ["scratchpad", "memo"], hasPopover: true, requiresKeyboardFocus: true),
        WidgetDescriptor(kind: "mail.unread", displayName: "Mail Unread", category: .mail, symbolName: "envelope.badge.fill", supportedSizes: [.s1, .s2], defaultSize: .s2, keywords: ["inbox", "email"]),

        // MARK: Media & Photos
        WidgetDescriptor(kind: "media.nowPlaying", displayName: "Now Playing", category: .media, symbolName: "music.note", supportedSizes: [.s2, .s3], defaultSize: .s2, keywords: ["spotify", "apple music", "audio"]),
        WidgetDescriptor(kind: "media.nowPlayingMini", displayName: "Now Playing Mini", category: .media, symbolName: "play.circle.fill", supportedSizes: [.s1], defaultSize: .s1, keywords: ["music", "compact"]),
        WidgetDescriptor(kind: "media.nowPlayingBar", displayName: "Now Playing Bar", category: .media, symbolName: "music.note.list", supportedSizes: [.s3], defaultSize: .s3, keywords: ["music", "wide", "progress"]),
        WidgetDescriptor(kind: "photos.recentPhoto", displayName: "Recent Photo", category: .photos, symbolName: "photo.fill", supportedSizes: [.s1, .s2], defaultSize: .s1, requiredPermissions: [.photos], keywords: ["gallery", "library"]),
        WidgetDescriptor(kind: "media.voiceMemo", displayName: "Voice Memo", category: .media, symbolName: "waveform", supportedSizes: [.s2], defaultSize: .s2, requiredPermissions: [.microphone], keywords: ["record", "audio", "mic"]),

        // MARK: System & Controls
        WidgetDescriptor(kind: "system.battery", displayName: "Battery", category: .system, symbolName: "battery.75", supportedSizes: [.s1], defaultSize: .s1, keywords: ["power", "charging", "ring"]),
        WidgetDescriptor(kind: "system.cpu", displayName: "CPU", category: .system, symbolName: "cpu", supportedSizes: [.s1, .s2], defaultSize: .s2, keywords: ["processor", "chart", "sparkline"]),
        WidgetDescriptor(kind: "system.ram", displayName: "RAM", category: .system, symbolName: "memorychip", supportedSizes: [.s1, .s2], defaultSize: .s1, keywords: ["memory", "chart"]),
        WidgetDescriptor(kind: "system.network", displayName: "Network", category: .system, symbolName: "network", supportedSizes: [.s2], defaultSize: .s2, keywords: ["bandwidth", "speed", "chart"]),
        WidgetDescriptor(kind: "system.downUp", displayName: "Download / Upload", category: .system, symbolName: "arrow.up.arrow.down", supportedSizes: [.s1, .s2], defaultSize: .s1, keywords: ["traffic", "network"]),
        WidgetDescriptor(kind: "system.storage", displayName: "Storage", category: .system, symbolName: "internaldrive.fill", supportedSizes: [.s1], defaultSize: .s1, keywords: ["disk", "ssd", "ring"]),
        WidgetDescriptor(kind: "system.audioOutput", displayName: "Audio Output", category: .system, symbolName: "speaker.wave.2.fill", supportedSizes: [.s1, .s2], defaultSize: .s2, keywords: ["airpods", "speakers", "volume"], hasPopover: true),
        WidgetDescriptor(kind: "system.appVolume", displayName: "App Volume", category: .system, symbolName: "slider.horizontal.3", supportedSizes: [.s2], defaultSize: .s2, keywords: ["mixer", "sound"], hasPopover: true),
        WidgetDescriptor(kind: "system.micMute", displayName: "Mic Mute", category: .system, symbolName: "mic.fill", supportedSizes: [.s1], defaultSize: .s1, keywords: ["mute", "input", "live"]),
        WidgetDescriptor(kind: "system.quickToggles", displayName: "Quick Toggles", category: .system, symbolName: "switch.2", supportedSizes: [.s2, .s3], defaultSize: .s2, keywords: ["wifi", "bluetooth", "dark mode", "focus", "sleep", "lock"], hasPopover: true),
        WidgetDescriptor(kind: "system.screenshotCapture", displayName: "Screenshot Capture", category: .system, symbolName: "camera.viewfinder", supportedSizes: [.s2], defaultSize: .s2, keywords: ["capture", "window", "region"]),
        WidgetDescriptor(kind: "system.recentScreenshots", displayName: "Recent Screenshots", category: .system, symbolName: "photo.stack", supportedSizes: [.s1, .s2], defaultSize: .s2, keywords: ["captures", "images"], hasPopover: true),
        WidgetDescriptor(kind: "system.clipboard", displayName: "Clipboard", category: .system, symbolName: "doc.on.clipboard", supportedSizes: [.s2], defaultSize: .s2, keywords: ["pasteboard", "copy"]),
        WidgetDescriptor(kind: "system.emojiPicker", displayName: "Emoji Picker", category: .system, symbolName: "face.smiling", supportedSizes: [.s1], defaultSize: .s1, keywords: ["symbols", "characters"], hasPopover: true),
        WidgetDescriptor(kind: "system.colorPicker", displayName: "Color Picker", category: .system, symbolName: "eyedropper", supportedSizes: [.s1, .s2], defaultSize: .s1, keywords: ["hex", "swatches"]),
        WidgetDescriptor(kind: "system.converter", displayName: "Converter", category: .system, symbolName: "arrow.left.arrow.right.circle", supportedSizes: [.s2], defaultSize: .s2, keywords: ["units", "currency"], hasPopover: true, requiresKeyboardFocus: true),
        WidgetDescriptor(kind: "system.calculator", displayName: "Calculator", category: .system, symbolName: "plus.forwardslash.minus", supportedSizes: [.s1, .s2], defaultSize: .s1, keywords: ["math", "numbers"], hasPopover: true),

        // MARK: Weather
        WidgetDescriptor(kind: "weather.today", displayName: "Weather", category: .weather, symbolName: "cloud.sun.fill", supportedSizes: [.s1, .s2], defaultSize: .s2, keywords: ["temperature", "current"]),
        WidgetDescriptor(kind: "weather.details", displayName: "Weather Details", category: .weather, symbolName: "wind", supportedSizes: [.s2], defaultSize: .s2, keywords: ["wind", "rain", "feels like"]),
        WidgetDescriptor(kind: "weather.forecast4", displayName: "Forecast (4 Days)", category: .weather, symbolName: "calendar.day.timeline.leading", supportedSizes: [.s2, .s3], defaultSize: .s2, keywords: ["week", "forecast"]),
        WidgetDescriptor(kind: "weather.todayForecast", displayName: "Today & Forecast", category: .weather, symbolName: "sun.min.fill", supportedSizes: [.s3], defaultSize: .s3, keywords: ["outlook"]),
        WidgetDescriptor(kind: "weather.status", displayName: "Weather Status", category: .weather, symbolName: "thermometer.medium", supportedSizes: [.s1], defaultSize: .s1, keywords: ["condition"]),
        WidgetDescriptor(kind: "weather.hourly", displayName: "Hourly Weather", category: .weather, symbolName: "clock.badge.questionmark", supportedSizes: [.s2, .s3], defaultSize: .s3, keywords: ["hours", "temp"]),
        WidgetDescriptor(kind: "weather.windCompass", displayName: "Wind Compass", category: .weather, symbolName: "safari", supportedSizes: [.s1], defaultSize: .s1, keywords: ["direction", "speed"]),
        WidgetDescriptor(kind: "weather.sunriseSunset", displayName: "Sunrise & Sunset", category: .weather, symbolName: "sunrise.fill", supportedSizes: [.s2], defaultSize: .s2, keywords: ["arc", "daylight", "sun"]),

        // MARK: Finance / Stocks / Crypto / Commerce / Analytics / Social / Developer
        WidgetDescriptor(kind: "finance.stocksSingle", displayName: "Stock Ticker", category: .stocks, symbolName: "chart.line.uptrend.xyaxis", supportedSizes: [.s2], defaultSize: .s2, keywords: ["aapl", "nvda", "sparkline", "market"]),
        WidgetDescriptor(kind: "finance.stocksList", displayName: "Stocks Watchlist", category: .stocks, symbolName: "list.bullet.rectangle", supportedSizes: [.s2, .s3], defaultSize: .s3, keywords: ["tickers", "portfolio"]),
        WidgetDescriptor(kind: "finance.crypto", displayName: "Crypto", category: .crypto, symbolName: "bitcoinsign.circle.fill", supportedSizes: [.s2], defaultSize: .s2, keywords: ["btc", "eth", "sol"]),
        WidgetDescriptor(kind: "commerce.stripe", displayName: "Stripe Revenue", category: .commerce, symbolName: "creditcard.fill", supportedSizes: [.s2], defaultSize: .s2, connectedService: .stripe, keywords: ["mrr", "revenue", "finance"], hasPopover: true),
        WidgetDescriptor(kind: "commerce.polar", displayName: "Polar Revenue", category: .finance, symbolName: "snowflake", supportedSizes: [.s2], defaultSize: .s2, connectedService: .polar, keywords: ["revenue", "subscriptions"], hasPopover: true),
        WidgetDescriptor(kind: "commerce.dodo", displayName: "Dodo Payments", category: .finance, symbolName: "dollarsign.circle.fill", supportedSizes: [.s2], defaultSize: .s2, connectedService: .dodoPayments, keywords: ["payments", "revenue"], hasPopover: true),
        WidgetDescriptor(kind: "commerce.shopify", displayName: "Shopify Sales", category: .commerce, symbolName: "bag.fill", supportedSizes: [.s2], defaultSize: .s2, connectedService: .shopify, keywords: ["store", "orders"], hasPopover: true),
        WidgetDescriptor(kind: "analytics.plausible", displayName: "Plausible Analytics", category: .analytics, symbolName: "chart.bar.xaxis", supportedSizes: [.s2], defaultSize: .s2, connectedService: .plausible, keywords: ["visitors", "traffic"], hasPopover: true),
        WidgetDescriptor(kind: "analytics.dataFast", displayName: "DataFast Analytics", category: .analytics, symbolName: "waveform.path.ecg", supportedSizes: [.s2], defaultSize: .s2, connectedService: .dataFast, keywords: ["visitors", "revenue"], hasPopover: true),
        WidgetDescriptor(kind: "social.x", displayName: "X Followers", category: .social, symbolName: "person.2.fill", supportedSizes: [.s1, .s2], defaultSize: .s1, connectedService: .xTwitter, keywords: ["twitter", "audience"], hasPopover: true),
        WidgetDescriptor(kind: "social.tiktok", displayName: "TikTok Followers", category: .social, symbolName: "music.note.tv", supportedSizes: [.s1, .s2], defaultSize: .s1, connectedService: .tiktok, keywords: ["social", "views"], hasPopover: true),
        WidgetDescriptor(kind: "social.youtube", displayName: "YouTube Subscribers", category: .social, symbolName: "play.rectangle.fill", supportedSizes: [.s1, .s2], defaultSize: .s1, connectedService: .youtube, keywords: ["subs", "channel"], hasPopover: true),
        WidgetDescriptor(kind: "dev.resend", displayName: "Resend Emails", category: .developer, symbolName: "paperplane.fill", supportedSizes: [.s2], defaultSize: .s2, connectedService: .resend, keywords: ["email", "transactional"], hasPopover: true),
        WidgetDescriptor(kind: "dev.dub", displayName: "Dub Link Clicks", category: .developer, symbolName: "link", supportedSizes: [.s2], defaultSize: .s2, connectedService: .dub, keywords: ["shortlinks", "clicks"], hasPopover: true),
        WidgetDescriptor(kind: "dev.github", displayName: "GitHub PRs", category: .developer, symbolName: "arrow.triangle.pull", supportedSizes: [.s2, .s3], defaultSize: .s3, connectedService: .github, keywords: ["prs", "pull requests", "review", "tagged", "github"], hasPopover: true),
        WidgetDescriptor(kind: "dev.jira", displayName: "Jira Active Sprint", category: .developer, symbolName: "checklist.checked", supportedSizes: [.s2, .s3], defaultSize: .s3, connectedService: .jira, keywords: ["jira", "sprint", "tickets", "issues", "atlassian"], hasPopover: true),
        WidgetDescriptor(kind: "dev.linear", displayName: "Linear Issues", category: .developer, symbolName: "square.stack.3d.up.fill", supportedSizes: [.s2], defaultSize: .s2, connectedService: .linear, keywords: ["tasks", "assigned"], hasPopover: true),
        WidgetDescriptor(kind: "dev.supabase", displayName: "Supabase Health", category: .developer, symbolName: "bolt.fill", supportedSizes: [.s2], defaultSize: .s2, connectedService: .supabase, keywords: ["database", "postgres", "health"], hasPopover: true)
    ]

    public static func descriptor(for kind: String) -> WidgetDescriptor? {
        allDescriptors.first { $0.kind == kind }
    }

    public static func filtered(category: WidgetCategory, searchQuery: String) -> [WidgetDescriptor] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return allDescriptors.filter { desc in
            if category != .all && desc.category != category {
                return false
            }
            if trimmed.isEmpty { return true }
            return desc.displayName.lowercased().contains(trimmed) ||
                desc.category.rawValue.lowercased().contains(trimmed) ||
                desc.kind.lowercased().contains(trimmed) ||
                desc.keywords.contains(where: { $0.lowercased().contains(trimmed) })
        }
    }
}
