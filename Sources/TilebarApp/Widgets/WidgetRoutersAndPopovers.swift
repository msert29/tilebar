import SwiftUI
import AppKit
import TilebarCore

// MARK: - Main Tile Content Router

public struct WidgetTileContentRouter: View {
    public let instance: WidgetInstance
    public let descriptor: WidgetDescriptor
    public let size: TileSize
    @ObservedObject public var coordinator: TilebarCoordinator

    public var body: some View {
        let theme = coordinator.currentTheme()
        let k = instance.kind

        if k.hasPrefix("clock.stopwatch") || k.hasPrefix("clock.timer") ||
            k.hasPrefix("clock.pomodoro") || k.hasPrefix("clock.posture") || k.hasPrefix("clock.drinkWater") {
            TimerAndHealthTile(kind: k, size: size, theme: theme, store: coordinator.interactive)
        } else if k.hasPrefix("clock.") {
            ClockTimeTile(kind: k, size: size, theme: theme, clock: coordinator.clock, weather: coordinator.weather, preferences: coordinator.preferences)
        } else if k.hasPrefix("calendar.") || k.hasPrefix("reminders.") || k.hasPrefix("notes.") || k.hasPrefix("mail.") {
            CalendarAndTasksTile(
                kind: k,
                size: size,
                theme: theme,
                calendar: coordinator.calendar,
                reminders: coordinator.reminders,
                weather: coordinator.weather,
                interactive: coordinator.interactive,
                audio: coordinator.audio,
                permissions: coordinator.permissions,
                preferences: coordinator.preferences
            )
        } else if k.hasPrefix("media.") || k.hasPrefix("photos.") {
            MediaAndPhotosTile(
                kind: k,
                size: size,
                theme: theme,
                nowPlaying: coordinator.nowPlaying,
                interactive: coordinator.interactive,
                permissions: coordinator.permissions
            )
        } else if k.hasPrefix("weather.") {
            WeatherTileView(kind: k, size: size, theme: theme, weather: coordinator.weather, preferences: coordinator.preferences)
        } else if k.hasPrefix("system.") {
            SystemAndControlsTile(
                kind: k,
                size: size,
                theme: theme,
                stats: coordinator.systemStats,
                audio: coordinator.audio,
                toggles: coordinator.quickToggles,
                screenshots: coordinator.screenshots,
                interactive: coordinator.interactive,
                preferences: coordinator.preferences
            )
        } else if k.hasPrefix("apps.") {
            AppsAndFilesTile(
                instance: instance,
                size: size,
                theme: theme,
                files: coordinator.files,
                interactive: coordinator.interactive,
                coordinator: coordinator
            )
        } else {
            FinanceAndConnectedTile(
                instance: instance,
                descriptor: descriptor,
                size: size,
                theme: theme,
                quotes: coordinator.quotes,
                connected: coordinator.connectedServices,
                coordinator: coordinator
            )
        }
    }
}

// MARK: - Widget Popover Content Router (§6.5)

public struct WidgetPopoverContentRouter: View {
    public let instance: WidgetInstance
    public let descriptor: WidgetDescriptor
    @ObservedObject public var coordinator: TilebarCoordinator
    @ObservedObject private var connectedServices: ConnectedServicesProvider

    @State private var newReminderTitle = ""
    @State private var calcDisplay = "0"
    @State private var calcPending: Double?
    @State private var calcOp: String?
    @State private var convertInput = "10"
    @State private var convertUnitIdx = 0

    public init(instance: WidgetInstance, descriptor: WidgetDescriptor, coordinator: TilebarCoordinator) {
        self.instance = instance
        self.descriptor = descriptor
        self.coordinator = coordinator
        self._connectedServices = ObservedObject(wrappedValue: coordinator.connectedServices)
    }

    public var body: some View {
        let theme = coordinator.currentTheme()
        VStack(alignment: .leading, spacing: 12) {
            // Header: icon + bold title + count capsule
            HStack(spacing: 8) {
                Image(systemName: descriptor.symbolName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.accentColor)
                Text(descriptor.displayName)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                if let count = popoverBadgeCount {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
                Spacer()
                Button(action: { coordinator.closePopover() }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(theme.textSecondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
            }

            Divider().background(Color.white.opacity(0.12))

            popoverBody(theme: theme)
        }
        .padding(16)
        .frame(width: 340)
        .frame(maxHeight: 390)
        .background(DockGlassBackdrop(theme: theme, cornerRadius: theme.panelRadius))
    }

    private var popoverBadgeCount: Int? {
        switch instance.kind {
        case "system.quickToggles": return QuickToggleKind.allCases.count
        case "apps.fileShelf": return coordinator.interactive.shelfFiles.count
        case "apps.downloads": return coordinator.files.downloads.count
        case "apps.recentFiles": return coordinator.files.recentFiles.count
        case "system.audioOutput": return coordinator.audio.outputDevices.count
        case "reminders.todos": return coordinator.reminders.state.value?.count
        case "dev.github": return connectedServices.filteredGitHubPRs.count
        case "dev.jira": return connectedServices.jiraTickets.count
        default: return nil
        }
    }

    @ViewBuilder
    private func popoverBody(theme: TilebarTheme) -> some View {
        switch instance.kind {
        case "system.quickToggles":
            // Exact spec (§5): lists every toggle with icon, name, "Shown on dock / Hidden from dock" and a switch
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(QuickToggleKind.allCases) { kind in
                        let shown = coordinator.preferences.shownQuickToggles.contains(kind)
                        let active = coordinator.quickToggles.states[kind] ?? false
                        HStack(spacing: 10) {
                            Button(action: { coordinator.quickToggles.toggle(kind) }) {
                                Circle()
                                    .fill(active ? TilebarTheme.activeBlue : Color.white.opacity(0.12))
                                    .frame(width: 32, height: 32)
                                    .overlay(
                                        Image(systemName: kind.symbolName)
                                            .font(.system(size: 13))
                                            .foregroundStyle(.white)
                                    )
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(kind.displayName)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(shown ? "Shown on dock" : "Hidden from dock")
                                    .font(.system(size: 11))
                                    .foregroundStyle(theme.textSecondary)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { shown },
                                set: { isOn in
                                    if isOn {
                                        coordinator.preferences.shownQuickToggles.insert(kind)
                                    } else {
                                        coordinator.preferences.shownQuickToggles.remove(kind)
                                    }
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
                    }
                }
            }

        case "system.audioOutput", "system.appVolume":
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "speaker.fill").foregroundStyle(theme.textSecondary)
                    Slider(
                        value: Binding(
                            get: { Double(coordinator.audio.outputVolume) },
                            set: { coordinator.audio.setOutputVolume(Float($0)) }
                        ),
                        in: 0...1
                    )
                    Image(systemName: "speaker.wave.3.fill").foregroundStyle(.white)
                }
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(coordinator.audio.outputDevices) { dev in
                            Button(action: { coordinator.audio.selectOutputDevice(dev.id) }) {
                                HStack {
                                    Image(systemName: dev.isDefault ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(dev.isDefault ? TilebarTheme.activeBlue : theme.textSecondary)
                                    Text(dev.name)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(.white)
                                    Spacer()
                                }
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(dev.isDefault ? 0.14 : 0.06)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

        case "apps.appFolder":
            let apps = instance.config.list("apps", default: [
                "com.apple.Safari", "com.apple.mail", "com.apple.Notes", "com.apple.Terminal", "com.apple.finder", "com.apple.systempreferences"
            ])
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
                ForEach(apps, id: \.self) { bid in
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
                        Button(action: {
                            NSWorkspace.shared.openApplication(at: url, configuration: .init())
                            coordinator.closePopover()
                        }) {
                            VStack(spacing: 4) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                    .resizable()
                                    .frame(width: 44, height: 44)
                                Text(url.deletingPathExtension().lastPathComponent)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

        case "apps.folder", "apps.downloads", "apps.recentFiles", "apps.finderSearch", "system.recentScreenshots":
            let entries: [FileEntry] = {
                switch instance.kind {
                case "apps.downloads": return coordinator.files.downloads
                case "apps.recentFiles": return coordinator.files.recentFiles
                case "apps.finderSearch": return coordinator.files.spotlightResults
                case "system.recentScreenshots": return coordinator.screenshots.recentScreenshots
                default:
                    let path = instance.config.string("folderPath", default: "~/Downloads")
                    return FilesProvider.listFiles(in: URL(fileURLWithPath: (path as NSString).expandingTildeInPath), limit: 25)
                }
            }()
            ScrollView {
                VStack(spacing: 6) {
                    if entries.isEmpty {
                        Text("No files found")
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textSecondary)
                            .padding(.vertical, 20)
                    } else {
                        ForEach(entries) { entry in
                            Button(action: {
                                NSWorkspace.shared.open(entry.url)
                                coordinator.closePopover()
                            }) {
                                HStack(spacing: 8) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: entry.url.path))
                                        .resizable()
                                        .frame(width: 20, height: 20)
                                    Text(entry.name)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(7)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

        case "apps.fileShelf":
            ScrollView {
                VStack(spacing: 6) {
                    if coordinator.interactive.shelfFiles.isEmpty {
                        Text("Drag and drop files onto the File Shelf tile to hold them temporarily.")
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textSecondary)
                            .padding(.vertical, 16)
                    } else {
                        ForEach(coordinator.interactive.shelfFiles, id: \.self) { url in
                            HStack(spacing: 8) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                    .resizable()
                                    .frame(width: 22, height: 22)
                                Text(url.lastPathComponent)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                                Button(action: { coordinator.interactive.removeShelfFile(url) }) {
                                    Image(systemName: "xmark.circle.fill").foregroundStyle(theme.textSecondary)
                                }.buttonStyle(.plain)
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
                            .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider(object: url as NSURL) }
                        }
                    }
                }
            }

        case "reminders.todos":
            if case .needsPermission(let perm) = coordinator.reminders.state {
                VStack(spacing: 10) {
                    Image(systemName: perm.symbolName)
                        .font(.system(size: 28))
                        .foregroundStyle(TilebarTheme.focusOrange)
                    Text("Reminders access is required")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Button("Grant Reminders Access") {
                        coordinator.permissions.request(.reminders)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
            } else {
                VStack(spacing: 8) {
                    HStack {
                        TextField("New reminder…", text: $newReminderTitle)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .frame(height: 30)
                            .background(Capsule().fill(Color.white.opacity(0.10)))
                            .onSubmit {
                                coordinator.reminders.addReminder(title: newReminderTitle)
                                newReminderTitle = ""
                            }
                        Button("Add") {
                            coordinator.reminders.addReminder(title: newReminderTitle)
                            newReminderTitle = ""
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    ScrollView {
                        VStack(spacing: 6) {
                            let items = coordinator.reminders.state.value ?? []
                            if items.isEmpty {
                                Text("No incomplete reminders found.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(theme.textSecondary)
                                    .padding(.vertical, 16)
                            } else {
                                ForEach(items) { item in
                                    Button(action: { coordinator.reminders.toggleComplete(id: item.id) }) {
                                        HStack {
                                            Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                                                .foregroundStyle(item.isCompleted ? TilebarTheme.positiveGreen : theme.textSecondary)
                                            Text(item.title)
                                                .font(.system(size: 12.5))
                                                .foregroundStyle(.white)
                                            Spacer()
                                        }
                                        .padding(8)
                                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }

        case "notes.quickNotes":
            TextEditor(text: Binding(
                get: { coordinator.interactive.quickNoteText },
                set: { coordinator.interactive.quickNoteText = $0 }
            ))
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 180)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))

        case "system.emojiPicker":
            let emojis = ["😀","🔥","🚀","✨","❤️","👍","🎉","💡","⚡","🎯","🧠","💻","📦","☀️","☕️","🎵","✅","👀","🙌","🛠️"]
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 10) {
                ForEach(emojis, id: \.self) { emoji in
                    Button(action: {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(emoji, forType: .string)
                        coordinator.closePopover()
                    }) {
                        Text(emoji).font(.system(size: 24))
                    }
                    .buttonStyle(.plain)
                }
            }

        case "system.converter":
            let num = Double(convertInput) ?? 0
            let outputs: [(String, String)] = [
                ("km → mi", String(format: "%.2f mi", num * 0.621371)),
                ("°C → °F", String(format: "%.1f °F", num * 9 / 5 + 32)),
                ("kg → lb", String(format: "%.2f lb", num * 2.20462)),
                ("USD → EUR", String(format: "€%.2f", num * 0.92))
            ]
            VStack(spacing: 10) {
                TextField("Value", text: $convertInput)
                    .textFieldStyle(.plain)
                    .font(theme.monoFont(16, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.10)))
                ForEach(outputs, id: \.0) { label, value in
                    HStack {
                        Text(label).foregroundStyle(theme.textSecondary)
                        Spacer()
                        Text(value).font(theme.monoFont(13, weight: .semibold)).foregroundStyle(.white)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
                }
            }

        case "system.calculator":
            VStack(spacing: 8) {
                Text(calcDisplay)
                    .font(theme.monoFont(26, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
                let rows = [["7","8","9","/"],["4","5","6","*"],["1","2","3","-"],["C","0","=","+"]]
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: 6) {
                        ForEach(row, id: \.self) { key in
                            Button(action: { handleCalcKey(key) }) {
                                Text(key)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity, minHeight: 34)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(["/","*","-","+","="].contains(key) ? TilebarTheme.focusOrange : Color.white.opacity(0.12)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

        default:
            if let service = descriptor.connectedService {
                connectedPopoverBody(service: service, theme: theme)
            } else if case .needsPermission(let perm) = coordinator.calendar.state {
                VStack(spacing: 10) {
                    Image(systemName: perm.symbolName)
                        .font(.system(size: 28))
                        .foregroundStyle(TilebarTheme.focusOrange)
                    Text("Calendar access is required")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Button("Grant Calendar Access") {
                        coordinator.permissions.request(.calendar)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
            } else {
                // Calendar events list fallback
                ScrollView {
                    VStack(spacing: 6) {
                        let events = coordinator.calendar.state.value ?? []
                        if events.isEmpty {
                            Text("No upcoming events in the next 7 days.")
                                .font(.system(size: 12))
                                .foregroundStyle(theme.textSecondary)
                                .padding(.vertical, 16)
                        } else {
                            ForEach(events) { ev in
                                HStack {
                                    Circle().fill(Color(hex: ev.colorHex) ?? TilebarTheme.activeBlue).frame(width: 7, height: 7)
                                    Text(ev.title).font(.system(size: 12.5)).foregroundStyle(.white).lineLimit(1)
                                    Spacer()
                                }
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func connectedPopoverBody(service: ConnectedService, theme: TilebarTheme) -> some View {
        let state = coordinator.connectedServices.state(for: service)
        if service == .github {
            githubPRPopoverBody(theme: theme)
        } else if service == .jira {
            jiraSprintPopoverBody(theme: theme)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if case .loaded(let metric, _) = state {
                    ForEach(Array(metric.details.enumerated()), id: \.offset) { _, pair in
                        HStack {
                            Text(pair.0).font(.system(size: 12)).foregroundStyle(theme.textSecondary)
                            Spacer()
                            Text(pair.1).font(theme.monoFont(12, weight: .semibold)).foregroundStyle(.white)
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.06)))
                    }
                }
                HStack {
                    Button("Configure Token…") {
                        coordinator.closePopover()
                        coordinator.openCustomizeSheet(for: instance)
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                    Button("Refresh") {
                        coordinator.connectedServices.refresh(service: service, config: instance.config, force: true)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private func githubPRPopoverBody(theme: TilebarTheme) -> some View {
        let all = connectedServices.githubPRs
        let selectedTab = connectedServices.selectedGitHubBucket
        let filtered = connectedServices.filteredGitHubPRs
        let reviewCount = all.filter { $0.bucket == .reviewRequested }.count
        let taggedCount = all.filter { $0.bucket == .mentioned }.count
        let mineCount = all.filter { $0.bucket == .authored }.count
        return VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ghFilterChip(label: "All (\(all.count))", active: selectedTab == nil) {
                        connectedServices.selectedGitHubBucket = nil
                    }
                    ghFilterChip(label: "Review (\(reviewCount))", active: selectedTab == .reviewRequested) {
                        connectedServices.selectedGitHubBucket = .reviewRequested
                    }
                    ghFilterChip(label: "Tagged (\(taggedCount))", active: selectedTab == .mentioned) {
                        connectedServices.selectedGitHubBucket = .mentioned
                    }
                    ghFilterChip(label: "Mine (\(mineCount))", active: selectedTab == .authored) {
                        connectedServices.selectedGitHubBucket = .authored
                    }
                }
            }

            ScrollView {
                VStack(spacing: 6) {
                    if filtered.isEmpty {
                        Text("No open pull requests in this category.")
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textSecondary)
                            .padding(.vertical, 18)
                    } else {
                        ForEach(filtered) { pr in
                            Button(action: {
                                if let url = pr.url { NSWorkspace.shared.open(url) }
                                coordinator.closePopover()
                            }) {
                                HStack(spacing: 8) {
                                    Text("#\(pr.number)")
                                        .font(theme.monoFont(11, weight: .bold))
                                        .foregroundStyle(TilebarTheme.activeBlue)
                                        .fixedSize()
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(pr.title)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Text(pr.repoName)
                                            .font(.system(size: 10))
                                            .foregroundStyle(theme.textSecondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 4)
                                    Text(pr.statusBadgeText)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(pr.bucket == .reviewRequested ? TilebarTheme.focusOrange : (pr.bucket == .mentioned ? TilebarTheme.darkModePurple : TilebarTheme.positiveGreen)))
                                        .fixedSize()
                                }
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack {
                Button("Authorize / Account…") {
                    coordinator.closePopover()
                    coordinator.openCustomizeSheet(for: instance)
                }
                .controlSize(.small)
                Spacer()
                Button("Refresh") {
                    coordinator.connectedServices.refresh(service: .github, force: true)
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func ghFilterChip(label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(Capsule().fill(active ? TilebarTheme.activeBlue : Color.white.opacity(0.10)))
        }
        .buttonStyle(.plain)
    }

    private func jiraSprintPopoverBody(theme: TilebarTheme) -> some View {
        let tickets = coordinator.connectedServices.jiraTickets
        return VStack(alignment: .leading, spacing: 10) {
            ScrollView {
                VStack(spacing: 6) {
                    if tickets.isEmpty {
                        Text("No tickets assigned to you in the active sprint.")
                            .font(.system(size: 12))
                            .foregroundStyle(theme.textSecondary)
                            .padding(.vertical, 18)
                    } else {
                        ForEach(tickets) { ticket in
                            Button(action: {
                                if let url = ticket.url { NSWorkspace.shared.open(url) }
                                coordinator.closePopover()
                            }) {
                                HStack(spacing: 8) {
                                    Text(ticket.key)
                                        .font(theme.monoFont(11, weight: .bold))
                                        .foregroundStyle(TilebarTheme.hydrationCyan)
                                        .fixedSize()
                                    Text(ticket.summary)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Spacer(minLength: 4)
                                    Text(ticket.statusName)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(
                                            ticket.statusTone == .inProgress ? TilebarTheme.activeBlue
                                            : (ticket.statusTone == .done ? TilebarTheme.positiveGreen : Color.white.opacity(0.22))
                                        ))
                                        .fixedSize()
                                }
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack {
                Button("Authorize / Site…") {
                    coordinator.closePopover()
                    coordinator.openCustomizeSheet(for: instance)
                }
                .controlSize(.small)
                Spacer()
                Button("Refresh") {
                    coordinator.connectedServices.refresh(service: .jira, force: true)
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func handleCalcKey(_ key: String) {
        if key == "C" {
            calcDisplay = "0"; calcPending = nil; calcOp = nil
        } else if ["+","-","*","/"].contains(key) {
            calcPending = Double(calcDisplay) ?? 0
            calcOp = key
            calcDisplay = "0"
        } else if key == "=" {
            let rhs = Double(calcDisplay) ?? 0
            let lhs = calcPending ?? rhs
            let res: Double
            switch calcOp {
            case "+": res = lhs + rhs
            case "-": res = lhs - rhs
            case "*": res = lhs * rhs
            case "/": res = rhs == 0 ? 0 : lhs / rhs
            default: res = rhs
            }
            calcDisplay = res.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(res))" : String(format: "%.4g", res)
            calcPending = nil; calcOp = nil
        } else {
            calcDisplay = calcDisplay == "0" ? key : calcDisplay + key
        }
    }
}

// MARK: - Customize… Configuration Sheet

public struct WidgetCustomizeFormView: View {
    public let instance: WidgetInstance
    public let descriptor: WidgetDescriptor
    @ObservedObject public var coordinator: TilebarCoordinator

    @State private var selectedSize: TileSize
    @State private var tokenInput: String = ""
    @State private var extraText: String = ""
    @State private var weatherCityInput: String = ""
    @State private var useCurrentLocation: Bool = true
    @State private var jiraSiteInput: String = ""
    @State private var jiraEmailInput: String = ""
    @State private var oauthClientIDInput: String = ""
    @State private var oauthClientSecretInput: String = ""
    @State private var connectionPhase: ConnectionPhase = .idle

    private enum ConnectionPhase: Equatable {
        case idle
        case connecting
        case succeeded(String)
        case failed(String)
    }

    private var isWeatherWidget: Bool {
        instance.kind.hasPrefix("weather.") || instance.kind == "clock.todayWeather" || instance.kind == "calendar.sevenDaysWeather"
    }

    public init(instance: WidgetInstance, descriptor: WidgetDescriptor, coordinator: TilebarCoordinator) {
        self.instance = instance
        self.descriptor = descriptor
        self.coordinator = coordinator
        _selectedSize = State(initialValue: instance.size)
        if let service = descriptor.connectedService {
            _tokenInput = State(initialValue: KeychainStore.shared.token(for: service) ?? "")
        }
        _extraText = State(initialValue: instance.config.string("symbol", default: instance.config.string("repo", default: instance.config.string("folderPath"))))
        _weatherCityInput = State(initialValue: coordinator.preferences.weatherCity)
        _useCurrentLocation = State(initialValue: coordinator.preferences.weatherUseCurrentLocation)
        if let jiraCreds = JiraAPIClient.loadCredentials() {
            _jiraSiteInput = State(initialValue: jiraCreds.siteDomain)
            _jiraEmailInput = State(initialValue: jiraCreds.email)
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: descriptor.symbolName).font(.title3).foregroundStyle(Color.accentColor)
                Text("Customize \(descriptor.displayName)").font(.headline)
                Spacer()
            }

            if descriptor.supportedSizes.count > 1 {
                Picker("Tile Width", selection: $selectedSize) {
                    ForEach(descriptor.supportedSizes, id: \.self) { sz in
                        Text(sz.displayName).tag(sz)
                    }
                }
                .pickerStyle(.segmented)
            }

            if descriptor.connectedService == .github {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Connect GitHub to pull PRs to review, tagged PRs, and your open PRs.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        Button("Authorize in Browser") {
                            GitHubAPIClient.openBrowserAuthPage()
                        }
                        .buttonStyle(.borderedProminent)

                        if GitHubAPIClient.isGHCLIInstalled() {
                            Button("Use GitHub CLI (gh)") {
                                if coordinator.connectedServices.connectGitHubFromCLI() {
                                    coordinator.closeCustomizeSheet()
                                }
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    SecureField("Paste GitHub token (ghp_…)", text: $tokenInput)
                        .textFieldStyle(.roundedBorder)

                    DisclosureGroup("OAuth Device Flow (optional Client ID)") {
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("GitHub OAuth App Client ID", text: $oauthClientIDInput)
                                .textFieldStyle(.roundedBorder)
                            Button("Open github.com/login/device") {
                                coordinator.connectedServices.startGitHubDeviceFlow(clientID: oauthClientIDInput)
                            }
                            .controlSize(.small)
                            if let code = coordinator.connectedServices.activeDeviceCodePrompt {
                                Text("Code copied: \(code.userCode)")
                                    .font(.system(.caption, design: .monospaced).bold())
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .padding(.top, 4)
                    }
                    .font(.caption)

                    if let msg = coordinator.connectedServices.oauthStatusMessage {
                        Text(msg).font(.caption).foregroundStyle(.secondary)
                    }
                }
            } else if descriptor.connectedService == .jira {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Sign in with your Atlassian account in the browser (no API token needed). Works even when your org blocks personal API tokens.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        connectionPhase = .connecting
                        Task {
                            let result = await coordinator.connectedServices.signInWithAtlassianBrowser(preferredSite: jiraSiteInput)
                            await MainActor.run {
                                switch result {
                                case .success(let summary):
                                    connectionPhase = .succeeded(summary)
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                        coordinator.closeCustomizeSheet()
                                    }
                                case .failure(let error):
                                    connectionPhase = .failed(error.localizedDescription)
                                }
                            }
                        }
                    } label: {
                        Label("Sign in with Atlassian (Browser)", systemImage: "safari.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(connectionPhase == .connecting)

                    DisclosureGroup("Or connect with API Token") {
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("Jira site (e.g. yourcompany.atlassian.net)", text: $jiraSiteInput)
                                .textFieldStyle(.roundedBorder)
                            TextField("Atlassian email", text: $jiraEmailInput)
                                .textFieldStyle(.roundedBorder)
                            SecureField("Atlassian API token (saved in Keychain)", text: $tokenInput)
                                .textFieldStyle(.roundedBorder)
                            Button("Open Atlassian API Tokens Page") {
                                JiraAPIClient.openBrowserAuthPage()
                            }
                            .controlSize(.small)
                        }
                        .padding(.top, 4)
                    }
                    .font(.caption)

                    DisclosureGroup("Custom OAuth 2.0 App (advanced)") {
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("Atlassian OAuth Client ID", text: $oauthClientIDInput)
                                .textFieldStyle(.roundedBorder)
                            SecureField("Atlassian OAuth Client Secret", text: $oauthClientSecretInput)
                                .textFieldStyle(.roundedBorder)
                            Text("Callback URL: \(JiraAPIClient.oauthRedirectURI)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Button("Sign in with Custom OAuth App") {
                                coordinator.connectedServices.startJiraBrowserOAuth(
                                    clientID: oauthClientIDInput,
                                    clientSecret: oauthClientSecretInput
                                )
                            }
                            .controlSize(.small)
                        }
                        .padding(.top, 4)
                    }
                    .font(.caption)
                }
            } else if let service = descriptor.connectedService {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(service.rawValue) API Token (stored in Keychain)")
                        .font(.caption.weight(.semibold))
                    SecureField(service.tokenPlaceholder, text: $tokenInput)
                        .textFieldStyle(.roundedBorder)
                }
            }

            if isWeatherWidget {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Use my current location automatically", isOn: $useCurrentLocation)
                    HStack(spacing: 8) {
                        TextField("City (e.g. London, Istanbul, New York)", text: $weatherCityInput)
                            .textFieldStyle(.roundedBorder)
                            .disabled(useCurrentLocation)
                        Button("Locate Me") {
                            useCurrentLocation = true
                            coordinator.weather.useCurrentLocation(requestPermissionIfNeeded: true)
                        }
                        .controlSize(.small)
                    }
                    if let status = coordinator.weather.locationStatusMessage {
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } else if instance.kind.contains("stocks") || instance.kind.contains("crypto") {
                TextField("Ticker symbol (e.g. AAPL, NVDA, BTC)", text: $extraText)
                    .textFieldStyle(.roundedBorder)
            } else if instance.kind == "dev.github" {
                TextField("Optional owner/repo", text: $extraText)
                    .textFieldStyle(.roundedBorder)
            } else if instance.kind == "apps.folder" {
                TextField("Folder path (e.g. ~/Downloads)", text: $extraText)
                    .textFieldStyle(.roundedBorder)
            }

            // Live connection status banner (Connecting / Connected / Exact Failure Reason)
            switch connectionPhase {
            case .idle:
                EmptyView()
            case .connecting:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Connecting to \(descriptor.connectedService?.rawValue ?? descriptor.displayName)…")
                        .font(.caption.weight(.medium))
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.12)))
            case .succeeded(let message):
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(message)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.green.opacity(0.14)))
            case .failed(let reason):
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.red.opacity(0.14)))
            }

            HStack {
                if let service = descriptor.connectedService, KeychainStore.shared.token(for: service) != nil {
                    Button("Disconnect", role: .destructive) {
                        if service == .jira {
                            JiraAPIClient.clearCredentials()
                        } else {
                            KeychainStore.shared.removeToken(for: service)
                        }
                        tokenInput = ""
                        connectionPhase = .idle
                        coordinator.connectedServices.refreshAll(force: true)
                    }
                }
                Spacer()
                Button("Cancel") { coordinator.closeCustomizeSheet() }
                Button(connectionPhase == .connecting ? "Connecting…" : "Save") { saveChanges() }
                    .disabled(connectionPhase == .connecting)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private func saveChanges() {
        var updated = instance
        updated.size = selectedSize

        if isWeatherWidget {
            if useCurrentLocation {
                coordinator.weather.useCurrentLocation(requestPermissionIfNeeded: true)
            } else {
                let trimmed = weatherCityInput.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    coordinator.weather.setCity(named: trimmed)
                }
            }
        } else if instance.kind.contains("stocks") || instance.kind.contains("crypto"), !extraText.isEmpty {
            updated.config.stringValues["symbol"] = extraText.uppercased()
        } else if instance.kind == "apps.folder", !extraText.isEmpty {
            updated.config.stringValues["folderPath"] = extraText
        }

        if let service = descriptor.connectedService {
            let trimmed = tokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
            if service == .jira,
               let existingCreds = JiraAPIClient.loadCredentials(),
               (existingCreds.useAtlassianMCP == true || existingCreds.isOAuthBearer),
               trimmed == (KeychainStore.shared.token(for: .jira) ?? "") {
                coordinator.updateWidget(updated)
                coordinator.closeCustomizeSheet()
                return
            }
            if trimmed.isEmpty {
                if service == .jira {
                    JiraAPIClient.clearCredentials()
                } else {
                    KeychainStore.shared.removeToken(for: service)
                }
                coordinator.updateWidget(updated)
                coordinator.connectedServices.refreshAll(force: true)
                coordinator.closeCustomizeSheet()
                return
            }

            // Live verify before closing so user sees Connecting -> Connected or exact failure reason!
            connectionPhase = .connecting
            coordinator.updateWidget(updated)
            Task {
                let result = await coordinator.connectedServices.verifyAndSaveConnection(
                    service: service,
                    token: trimmed,
                    jiraSite: jiraSiteInput,
                    jiraEmail: jiraEmailInput,
                    config: updated.config
                )
                await MainActor.run {
                    switch result {
                    case .success(let summary):
                        connectionPhase = .succeeded(summary)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                            coordinator.closeCustomizeSheet()
                        }
                    case .failure(let error):
                        connectionPhase = .failed(error.localizedDescription)
                    }
                }
            }
            return
        }

        coordinator.updateWidget(updated)
        coordinator.closeCustomizeSheet()
    }
}
