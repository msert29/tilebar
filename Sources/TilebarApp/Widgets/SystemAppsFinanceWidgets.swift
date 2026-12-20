import SwiftUI
import AppKit
import UniformTypeIdentifiers
import TilebarCore

// MARK: - System & Controls Widgets

struct SystemAndControlsTile: View {
    let kind: String
    let size: TileSize
    let theme: TilebarTheme
    @ObservedObject var stats: SystemStatsProvider
    @ObservedObject var audio: AudioProvider
    @ObservedObject var toggles: QuickTogglesController
    @ObservedObject var screenshots: ScreenshotProvider
    @ObservedObject var interactive: InteractiveWidgetsStore
    let preferences: TilebarPreferences

    var body: some View {
        let snap = stats.snapshot
        switch kind {
        case "system.battery":
            let color: Color = snap.isCharging ? TilebarTheme.positiveGreen : (snap.batteryPercent <= 20 ? TilebarTheme.alertRed : TilebarTheme.positiveGreen)
            ZStack {
                TileProgressRing(progress: Double(snap.batteryPercent) / 100.0, color: color)
                    .frame(width: 54, height: 54)
                VStack(spacing: 0) {
                    if snap.isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(TilebarTheme.positiveGreen)
                    }
                    Text("\(snap.batteryPercent)%")
                        .font(theme.monoFont(13, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                }
            }
            .accessibilityLabel("Battery, \(snap.batteryPercent) percent\(snap.isCharging ? ", charging" : "")")

        case "system.cpu":
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("CPU")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    Text("\(Int(round(snap.cpuPercent)))%")
                        .font(theme.monoFont(14, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                }
                SparklineAreaChart(values: snap.cpuHistory.isEmpty ? [snap.cpuPercent, snap.cpuPercent] : snap.cpuHistory, color: TilebarTheme.activeBlue)
                    .frame(height: 36)
            }
            .padding(10)

        case "system.ram":
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("RAM")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                    Spacer()
                    Text("\(Int(round(snap.ramPercent)))%")
                        .font(theme.monoFont(13, weight: .bold))
                        .foregroundStyle(.white)
                }
                SparklineAreaChart(values: snap.ramHistory.isEmpty ? [snap.ramPercent, snap.ramPercent] : snap.ramHistory, color: TilebarTheme.darkModePurple)
                    .frame(height: 30)
                if size != .s1 {
                    Text(String(format: "%.1f / %.0f GB", snap.ramUsedGB, snap.ramTotalGB))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .padding(10)

        case "system.network":
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Label(formatRate(snap.netDownBytesPerSec), systemImage: "arrow.down")
                        .foregroundStyle(TilebarTheme.positiveGreen)
                    Label(formatRate(snap.netUpBytesPerSec), systemImage: "arrow.up")
                        .foregroundStyle(TilebarTheme.activeBlue)
                }
                .font(theme.monoFont(10.5, weight: .semibold))
                SparklineAreaChart(values: snap.netHistory.isEmpty ? [0, 0] : snap.netHistory, color: TilebarTheme.positiveGreen)
                    .frame(height: 34)
            }
            .padding(10)

        case "system.downUp":
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down").foregroundStyle(TilebarTheme.positiveGreen)
                    Text(formatRate(snap.netDownBytesPerSec))
                }
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up").foregroundStyle(TilebarTheme.activeBlue)
                    Text(formatRate(snap.netUpBytesPerSec))
                }
            }
            .font(theme.monoFont(11, weight: .semibold))
            .foregroundStyle(.white)
            .padding(8)

        case "system.storage":
            ZStack {
                TileProgressRing(progress: snap.diskPercent / 100.0, color: TilebarTheme.focusOrange)
                    .frame(width: 54, height: 54)
                VStack(spacing: 0) {
                    Text("\(Int(round(snap.diskFreeGB)))")
                        .font(theme.monoFont(13, weight: .bold))
                        .foregroundStyle(.white)
                    Text("GB free")
                        .font(.system(size: 8.5))
                        .foregroundStyle(theme.textSecondary)
                }
            }

        case "system.audioOutput":
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "speaker.wave.2.fill")
                        .foregroundStyle(TilebarTheme.activeBlue)
                    Text(audio.defaultOutputName)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                Slider(
                    value: Binding(
                        get: { Double(audio.outputVolume) },
                        set: { audio.setOutputVolume(Float($0)) }
                    ),
                    in: 0...1
                )
                .controlSize(.mini)
            }
            .padding(.horizontal, 10)

        case "system.appVolume":
            VStack(alignment: .leading, spacing: 4) {
                Label("App Volume", systemImage: "slider.horizontal.3")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                Text("Master \(Int(round(audio.outputVolume * 100)))%")
                    .font(theme.monoFont(13, weight: .bold))
                    .foregroundStyle(TilebarTheme.activeBlue)
            }
            .padding(10)

        case "system.micMute":
            Button(action: { audio.toggleMicMute() }) {
                ZStack {
                    TileProgressRing(
                        progress: 1.0,
                        color: audio.isMicMuted ? TilebarTheme.alertRed : TilebarTheme.positiveGreen
                    )
                    .frame(width: 52, height: 52)
                    Image(systemName: audio.isMicMuted ? "mic.slash.fill" : "mic.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(audio.isMicMuted ? TilebarTheme.alertRed : TilebarTheme.positiveGreen)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(audio.isMicMuted ? "Microphone muted" : "Microphone live")

        case "system.quickToggles":
            let visibleToggles = QuickToggleKind.allCases.filter { preferences.shownQuickToggles.contains($0) }
            let shown = Array(visibleToggles.prefix(size == .s3 ? 6 : 4))
            HStack(spacing: 8) {
                ForEach(shown) { item in
                    let isOn = toggles.states[item] ?? false
                    Button(action: { toggles.toggle(item) }) {
                        Circle()
                            .fill(isOn ? toggleColor(item) : Color.white.opacity(0.12))
                            .frame(width: 34, height: 34)
                            .overlay(
                                Image(systemName: item.symbolName)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(.white)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(item.displayName)
                    .accessibilityLabel("\(item.displayName), \(isOn ? "on" : "off")")
                }
            }
            .padding(.horizontal, 10)

        case "system.screenshotCapture":
            HStack(spacing: 8) {
                captureButton("macwindow", "Window") { screenshots.capture(mode: .window) }
                captureButton("viewfinder", "Region") { screenshots.capture(mode: .region) }
                captureButton("display", "Screen") { screenshots.capture(mode: .screen) }
            }
            .padding(.horizontal, 8)

        case "system.recentScreenshots":
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: "photo.stack")
                        .foregroundStyle(TilebarTheme.activeBlue)
                    Text("Screenshots")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                }
                Text(screenshots.recentScreenshots.first?.name ?? "None yet")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(2)
            }
            .padding(10)

        case "system.clipboard":
            VStack(alignment: .leading, spacing: 4) {
                Label("Clipboard", systemImage: "doc.on.clipboard")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                Text(interactive.latestClipboardText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white)
                    .lineLimit(2)
            }
            .padding(10)
            .onTapGesture {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(interactive.latestClipboardText, forType: .string)
            }

        case "system.emojiPicker":
            VStack(spacing: 2) {
                Text("😀")
                    .font(.system(size: 28))
                if theme.preferences.showTileLabels {
                    Text("Emoji")
                        .font(theme.labelFont)
                        .foregroundStyle(theme.textSecondary)
                }
            }

        case "system.colorPicker":
            VStack(spacing: 5) {
                Button(action: { interactive.pickColor() }) {
                    Image(systemName: "eyedropper.halffull")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                HStack(spacing: 4) {
                    ForEach(interactive.recentColorHexes.prefix(size == .s1 ? 3 : 6), id: \.self) { hex in
                        Circle()
                            .fill(Color(hex: hex) ?? .blue)
                            .frame(width: 14, height: 14)
                            .onTapGesture {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(hex, forType: .string)
                            }
                    }
                }
            }

        case "system.converter":
            VStack(alignment: .leading, spacing: 3) {
                Label("Converter", systemImage: "arrow.left.arrow.right.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(TilebarTheme.activeBlue)
                Text("1 km = 0.62 mi")
                    .font(theme.monoFont(12, weight: .medium))
                    .foregroundStyle(.white)
                Text("Click to convert")
                    .font(.system(size: 9.5))
                    .foregroundStyle(theme.textSecondary)
            }
            .padding(10)

        case "system.calculator":
            VStack(spacing: 3) {
                Image(systemName: "plus.forwardslash.minus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(TilebarTheme.focusOrange)
                if theme.preferences.showTileLabels {
                    Text("Calc")
                        .font(theme.labelFont)
                        .foregroundStyle(theme.textSecondary)
                }
            }

        default:
            EmptyView()
        }
    }

    private func toggleColor(_ kind: QuickToggleKind) -> Color {
        switch kind {
        case .darkMode: return TilebarTheme.darkModePurple
        case .focus: return TilebarTheme.focusOrange
        case .wifi, .bluetooth: return TilebarTheme.activeBlue
        case .keyboardLock: return TilebarTheme.alertRed
        default: return TilebarTheme.positiveGreen
        }
    }

    private func captureButton(_ sym: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: sym)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Text(label)
                    .font(.system(size: 9.5))
                    .foregroundStyle(theme.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .padding(.vertical, 8)
    }

    private func formatRate(_ bytesPerSec: Double) -> String {
        if bytesPerSec >= 1_048_576 {
            return String(format: "%.1fM", bytesPerSec / 1_048_576)
        }
        return String(format: "%.0fK", bytesPerSec / 1024)
    }
}

// MARK: - Apps & Files Widgets

struct AppsAndFilesTile: View {
    let instance: WidgetInstance
    let size: TileSize
    let theme: TilebarTheme
    @ObservedObject var files: FilesProvider
    @ObservedObject var interactive: InteractiveWidgetsStore
    let coordinator: TilebarCoordinator

    @State private var searchText: String = ""

    var body: some View {
        switch instance.kind {
        case "apps.pinnedApp":
            let bundleID = instance.config.string("bundleID", default: "com.apple.Safari")
            let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            let icon = appURL.map { NSWorkspace.shared.icon(forFile: $0.path) }
                ?? NSImage(systemSymbolName: "app.fill", accessibilityDescription: nil)!
            let isRunning = NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundleID }

            VStack(spacing: 3) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 44, height: 44)
                Circle()
                    .fill(isRunning ? Color.white : Color.clear)
                    .frame(width: 4, height: 4)
            }
            .onTapGesture {
                if let appURL {
                    NSWorkspace.shared.openApplication(at: appURL, configuration: .init())
                }
            }

        case "apps.appFolder":
            let bundleIDs = instance.config.list("apps", default: [
                "com.apple.Safari", "com.apple.mail", "com.apple.Notes", "com.apple.Terminal"
            ])
            VStack(spacing: 3) {
                LazyVGrid(columns: [GridItem(.fixed(20), spacing: 4), GridItem(.fixed(20), spacing: 4)], spacing: 4) {
                    ForEach(bundleIDs.prefix(4), id: \.self) { bid in
                        let img = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid)
                            .map { NSWorkspace.shared.icon(forFile: $0.path) }
                            ?? NSImage(systemSymbolName: "app", accessibilityDescription: nil)!
                        Image(nsImage: img).resizable().frame(width: 20, height: 20)
                    }
                }
                if theme.preferences.showTileLabels {
                    Text(instance.config.string("title", default: "Apps"))
                        .font(.system(size: 10))
                        .foregroundStyle(theme.textSecondary)
                }
            }

        case "apps.folder":
            let path = instance.config.string("folderPath", default: "~/Downloads")
            let name = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).lastPathComponent
            VStack(spacing: 4) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(TilebarTheme.activeBlue)
                Text(name)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
            }
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                copyDroppedFiles(providers, toFolder: URL(fileURLWithPath: (path as NSString).expandingTildeInPath))
            }

        case "apps.bookmarks":
            VStack(spacing: 4) {
                Image(systemName: "bookmark.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(TilebarTheme.focusOrange)
                Text("Bookmarks")
                    .font(theme.labelFont)
                    .foregroundStyle(theme.textSecondary)
            }

        case "apps.fileShelf":
            VStack(spacing: 4) {
                Image(systemName: interactive.shelfFiles.isEmpty ? "tray" : "tray.full.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(interactive.shelfFiles.isEmpty ? theme.textSecondary : TilebarTheme.activeBlue)
                Text(interactive.shelfFiles.isEmpty ? "File Shelf" : "\(interactive.shelfFiles.count) held")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(theme.textPrimary)
            }
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                acceptShelfDrop(providers)
            }

        case "apps.recentFiles":
            VStack(alignment: .leading, spacing: 4) {
                Label("Recent Files", systemImage: "clock.arrow.circlepath")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                Text(files.recentFiles.first?.name ?? "No recent files")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(2)
            }
            .padding(10)

        case "apps.downloads":
            let latest = files.downloads.first
            VStack(spacing: 4) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(TilebarTheme.positiveGreen)
                Text(latest?.name ?? "Downloads")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
            }
            .onTapGesture {
                if let url = latest?.url {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                } else {
                    let dl = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
                    NSWorkspace.shared.open(dl)
                }
            }

        case "apps.finderSearch":
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.textSecondary)
                TextField("Find files…", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white)
                    .onChange(of: searchText) { _, val in
                        files.runSpotlightSearch(query: val)
                    }
                    .onSubmit {
                        files.runSpotlightSearch(query: searchText)
                        coordinator.openPopover(for: instance)
                    }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(Capsule().fill(Color.white.opacity(0.10)))
            .padding(.horizontal, 10)
            .onTapGesture {
                coordinator.allowTemporaryKeyFocus()
            }

        case "apps.webSearch":
            HStack(spacing: 6) {
                Image(systemName: "globe")
                    .font(.system(size: 12))
                    .foregroundStyle(TilebarTheme.activeBlue)
                TextField("Search web…", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white)
                    .onSubmit {
                        let q = searchText.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                        if !q.isEmpty, let url = URL(string: "https://www.google.com/search?q=\(q)") {
                            NSWorkspace.shared.open(url)
                            searchText = ""
                        }
                    }
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(Capsule().fill(Color.white.opacity(0.10)))
            .padding(.horizontal, 10)
            .onTapGesture {
                coordinator.allowTemporaryKeyFocus()
            }

        case "apps.appSwitcher":
            let missing = coordinator.permissions.firstMissingPermission(in: [.accessibility, .screenRecording])
            if let missing {
                GrantAccessTileView(permission: missing, permissions: coordinator.permissions, theme: theme)
            } else {
                let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.prefix(4)
                HStack(spacing: 6) {
                    ForEach(Array(running), id: \.processIdentifier) { app in
                        if let icon = app.icon {
                            Button(action: { app.activate(options: []) }) {
                                Image(nsImage: icon)
                                    .resizable()
                                    .frame(width: 30, height: 30)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 8)
            }

        case "apps.airDrop":
            VStack(spacing: 4) {
                Image(systemName: "airplayaudio")
                    .font(.system(size: 22))
                    .foregroundStyle(TilebarTheme.activeBlue)
                Text("AirDrop")
                    .font(theme.labelFont)
                    .foregroundStyle(theme.textSecondary)
            }
            .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                sendViaAirDrop(providers)
            }

        default:
            EmptyView()
        }
    }

    private func acceptShelfDrop(_ providers: [NSItemProvider]) -> Bool {
        for p in providers {
            p.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    Task { @MainActor in interactive.addShelfFiles([url]) }
                }
            }
        }
        return true
    }

    private func sendViaAirDrop(_ providers: [NSItemProvider]) -> Bool {
        var collected: [URL] = []
        let group = DispatchGroup()
        for p in providers {
            group.enter()
            p.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    collected.append(url)
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            guard !collected.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else { return }
            service.perform(withItems: collected)
        }
        return true
    }

    private func copyDroppedFiles(_ providers: [NSItemProvider], toFolder destFolder: URL) -> Bool {
        for p in providers {
            p.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                if let data = item as? Data, let src = URL(dataRepresentation: data, relativeTo: nil) {
                    let target = destFolder.appendingPathComponent(src.lastPathComponent)
                    try? FileManager.default.copyItem(at: src, to: target)
                }
            }
        }
        return true
    }
}

// MARK: - Finance, Business & Developer Connected Widgets

struct FinanceAndConnectedTile: View {
    let instance: WidgetInstance
    let descriptor: WidgetDescriptor
    let size: TileSize
    let theme: TilebarTheme
    @ObservedObject var quotes: QuotesProvider
    @ObservedObject var connected: ConnectedServicesProvider
    let coordinator: TilebarCoordinator

    @State private var hovering = false

    var body: some View {
        if let service = descriptor.connectedService {
            connectedServiceBody(service)
        } else {
            quotesBody
        }
    }

    @ViewBuilder
    private var quotesBody: some View {
        switch instance.kind {
        case "finance.stocksSingle":
            let sym = instance.config.string("symbol", default: "AAPL").uppercased()
            if let q = quotes.quotes[sym] {
                let up = q.changePercent >= 0
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(q.symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                        Spacer()
                        Text(String(format: "%+.1f%%", q.changePercent))
                            .font(theme.monoFont(10.5, weight: .semibold))
                            .foregroundStyle(up ? TilebarTheme.positiveGreen : TilebarTheme.alertRed)
                    }
                    Text(String(format: "$%.2f", q.price))
                        .font(theme.monoFont(16, weight: .bold))
                        .foregroundStyle(.white)
                    SparklineAreaChart(values: q.sparkline, color: up ? TilebarTheme.positiveGreen : TilebarTheme.alertRed)
                        .frame(height: 20)
                }
                .padding(10)
            } else if let err = quotes.errorMessage {
                ErrorTileView(message: err, theme: theme) { quotes.refreshIfNeeded(force: true) }
            } else {
                SkeletonTileView(theme: theme)
            }

        case "finance.stocksList":
            let syms = ["AAPL", "NVDA", "MSFT"]
            VStack(spacing: 4) {
                ForEach(syms, id: \.self) { sym in
                    if let q = quotes.quotes[sym] {
                        let up = q.changePercent >= 0
                        HStack {
                            Text(q.symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            Spacer()
                            Text(String(format: "$%.1f", q.price)).font(theme.monoFont(11, weight: .medium)).foregroundStyle(.white)
                            Text(String(format: "%+.1f%%", q.changePercent))
                                .font(theme.monoFont(10, weight: .semibold))
                                .foregroundStyle(up ? TilebarTheme.positiveGreen : TilebarTheme.alertRed)
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                }
                if quotes.quotes.isEmpty {
                    SkeletonTileView(theme: theme)
                }
            }
            .padding(.horizontal, 12)

        case "finance.crypto":
            let sym = instance.config.string("symbol", default: "BTC").uppercased()
            if let q = quotes.quotes[sym] {
                let up = q.changePercent >= 0
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(q.symbol).font(.system(size: 12, weight: .bold)).foregroundStyle(TilebarTheme.focusOrange)
                        Spacer()
                        Text(String(format: "%+.1f%%", q.changePercent))
                            .font(theme.monoFont(10.5, weight: .semibold))
                            .foregroundStyle(up ? TilebarTheme.positiveGreen : TilebarTheme.alertRed)
                    }
                    Text(String(format: "$%.0f", q.price))
                        .font(theme.monoFont(18, weight: .bold))
                        .foregroundStyle(.white)
                    Text(q.name)
                        .font(.system(size: 10))
                        .foregroundStyle(theme.textSecondary)
                }
                .padding(10)
            } else {
                SkeletonTileView(theme: theme)
            }

        default:
            EmptyView()
        }
    }

    private func connectedServiceBody(_ service: ConnectedService) -> some View {
        let state = connected.state(for: service)
        return ZStack(alignment: .topTrailing) {
            Group {
                switch state {
                case .needsToken:
                    Button(action: { coordinator.openCustomizeSheet(for: instance) }) {
                        VStack(spacing: 4) {
                            Image(systemName: service.symbolName)
                                .font(.system(size: 15))
                                .foregroundStyle(theme.accentColor)
                            Text("Connect \(service.rawValue)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if service == .github || service == .jira {
                                Text("Click to authorize")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(theme.textSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(8)
                    }
                    .buttonStyle(.plain)

                case .loading:
                    SkeletonTileView(theme: theme)

                case .failed(let err):
                    ErrorTileView(message: err, theme: theme) {
                        connected.refresh(service: service, config: instance.config, force: true)
                    }

                case .loaded(let metric, let updatedAt):
                    if service == .github {
                        githubPRsTileBody(updatedAt: updatedAt)
                    } else if service == .jira {
                        jiraSprintTileBody(updatedAt: updatedAt)
                    } else {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(service.rawValue)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(theme.textSecondary)
                            Text(metric.primaryValue)
                                .font(theme.bigValueFont(compactScale: size == .s1 ? 0.65 : 0.80))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(hovering ? "Updated \(relativeUpdated(updatedAt))" : metric.secondaryLabel)
                                .font(.system(size: 10))
                                .foregroundStyle(metric.isPositive ? TilebarTheme.positiveGreen : theme.textSecondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                    }

                case .needsPermission(let perm):
                    GrantAccessTileView(permission: perm, permissions: coordinator.permissions, theme: theme)
                }
            }

            // Provider logo badge in top-right corner (§5)
            Text(service.badgeText)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.white.opacity(0.16)))
                .padding(7)
        }
        .onHover { hovering = $0 }
    }

    /// Bespoke iOS-style GitHub PR tile showing `#num title... [Review/Tagged/Open]`
    /// Respects whichever filter tab (`All`, `Review`, `Tagged`, `Mine`) the user selected in the popover.
    private func githubPRsTileBody(updatedAt: Date) -> some View {
        let prs = connected.filteredGitHubPRs
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(hovering ? "Updated \(relativeUpdated(updatedAt))" : connected.githubTileHeaderTitle)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
            }
            .padding(.trailing, 26)

            if prs.isEmpty {
                Spacer(minLength: 0)
                let emptyLabel: String = {
                    switch connected.selectedGitHubBucket {
                    case nil: return "No open PRs or reviews"
                    case .reviewRequested: return "No PRs to review"
                    case .mentioned: return "No tagged PRs"
                    case .authored: return "No open PRs by you"
                    }
                }()
                Label(emptyLabel, systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(TilebarTheme.positiveGreen)
                Spacer(minLength: 0)
            } else {
                ForEach(prs.prefix(3)) { pr in
                    HStack(spacing: 5) {
                        Text("#\(pr.number)")
                            .font(theme.monoFont(10.5, weight: .bold))
                            .foregroundStyle(TilebarTheme.activeBlue)
                            .fixedSize()
                        Text(pr.title)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 3)
                        Text(pr.statusBadgeText)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(githubBucketColor(pr.bucket)))
                            .fixedSize()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    /// Bespoke iOS-style Jira Active Sprint tile: `<ticket-number> <title.....> <status>`
    private func jiraSprintTileBody(updatedAt: Date) -> some View {
        let tickets = connected.jiraTickets
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(hovering ? "Updated \(relativeUpdated(updatedAt))" : "Active Sprint")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
            }
            .padding(.trailing, 26)

            if tickets.isEmpty {
                Spacer(minLength: 0)
                Label("No sprint tickets assigned", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(TilebarTheme.positiveGreen)
                Spacer(minLength: 0)
            } else {
                ForEach(tickets.prefix(3)) { ticket in
                    HStack(spacing: 5) {
                        Text(ticket.key)
                            .font(theme.monoFont(10.5, weight: .bold))
                            .foregroundStyle(TilebarTheme.hydrationCyan)
                            .fixedSize()
                        Text(ticket.summary)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 3)
                        Text(ticket.statusName)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(jiraToneColor(ticket.statusTone)))
                            .fixedSize()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private func githubBucketColor(_ bucket: GitHubPRBucket) -> Color {
        switch bucket {
        case .reviewRequested: return TilebarTheme.focusOrange
        case .mentioned: return TilebarTheme.darkModePurple
        case .authored: return TilebarTheme.positiveGreen
        }
    }

    private func jiraToneColor(_ tone: JiraStatusTone) -> Color {
        switch tone {
        case .inProgress: return TilebarTheme.activeBlue
        case .done: return TilebarTheme.positiveGreen
        case .todo: return Color.white.opacity(0.22)
        }
    }

    private func relativeUpdated(_ date: Date) -> String {
        let mins = max(0, Int(Date().timeIntervalSince(date) / 60))
        return mins == 0 ? "just now" : "\(mins)m ago"
    }
}
