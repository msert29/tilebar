import SwiftUI
import AppKit
import Photos
import TilebarCore

// MARK: - Calendar & Tasks Widgets

struct CalendarAndTasksTile: View {
    let kind: String
    let size: TileSize
    let theme: TilebarTheme
    @ObservedObject var calendar: CalendarProvider
    @ObservedObject var reminders: RemindersProvider
    @ObservedObject var weather: WeatherProvider
    @ObservedObject var interactive: InteractiveWidgetsStore
    @ObservedObject var audio: AudioProvider
    let permissions: PermissionService
    let preferences: TilebarPreferences

    var body: some View {
        switch kind {
        case "calendar.today", "calendar.nextEvent", "calendar.next3Events", "calendar.todayAgenda", "calendar.weekStrip", "calendar.nextMeeting", "calendar.meetingCenter":
            if case .needsPermission(let perm) = calendar.state {
                GrantAccessTileView(permission: perm, permissions: permissions, theme: theme)
            } else {
                calendarAuthorizedBody
            }

        case "calendar.sevenDaysWeather":
            sevenDaysWeatherTile

        case "calendar.monthProgress", "calendar.dayProgress", "calendar.yearProgress":
            progressMatrixTile

        case "reminders.todos":
            if case .needsPermission(let perm) = reminders.state {
                GrantAccessTileView(permission: perm, permissions: permissions, theme: theme)
            } else {
                remindersTile
            }

        case "notes.quickNotes":
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: "note.text")
                        .font(.system(size: 10))
                        .foregroundStyle(TilebarTheme.focusOrange)
                    Text("Quick Note")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                }
                Text(interactive.quickNoteText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(10)

        case "mail.unread":
            HStack(spacing: 10) {
                Image(systemName: "envelope.badge.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(TilebarTheme.activeBlue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(interactive.mailUnreadCount.map { "\($0) unread" } ?? "Mail")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    Text(interactive.latestMailSubject)
                        .font(theme.labelFont)
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .onTapGesture {
                interactive.refreshMailUnread()
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.mail") {
                    NSWorkspace.shared.openApplication(at: url, configuration: .init())
                }
            }

        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var calendarAuthorizedBody: some View {
        let today = calendar.todayEvents()
        let upcoming = calendar.upcomingEvents(limit: 3)

        switch kind {
        case "calendar.today":
            VStack(spacing: 2) {
                Text(shortDay(Date()).uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(TilebarTheme.alertRed)
                Text("\(Calendar.current.component(.day, from: Date()))")
                    .font(theme.bigValueFont(compactScale: 0.95))
                    .foregroundStyle(theme.textPrimary)
                Text("\(today.count) events")
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
            }

        case "calendar.nextEvent":
            if let ev = upcoming.first {
                VStack(alignment: .leading, spacing: 3) {
                    Text("NEXT EVENT")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(TilebarTheme.activeBlue)
                    Text(ev.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(2)
                    Text(timeString(ev.startDate))
                        .font(theme.labelFont)
                        .foregroundStyle(theme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
            } else {
                VStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(TilebarTheme.positiveGreen)
                    Text("All clear today")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                }
            }

        case "calendar.next3Events":
            VStack(alignment: .leading, spacing: 5) {
                if upcoming.isEmpty {
                    Text("No upcoming events")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.textSecondary)
                } else {
                    ForEach(upcoming.prefix(3)) { ev in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color(hex: ev.colorHex) ?? TilebarTheme.activeBlue)
                                .frame(width: 6, height: 6)
                            Text(ev.title)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(timeString(ev.startDate))
                                .font(.system(size: 10))
                                .foregroundStyle(theme.textSecondary)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)

        case "calendar.todayAgenda":
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(shortDay(Date()).uppercased())
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(TilebarTheme.alertRed)
                    Text("\(Calendar.current.component(.day, from: Date()))")
                        .font(theme.bigValueFont(compactScale: 0.95))
                        .foregroundStyle(theme.textPrimary)
                }
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(today.prefix(2)) { ev in
                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(Color(hex: ev.colorHex) ?? TilebarTheme.activeBlue)
                                .frame(width: 3, height: 14)
                            Text(ev.title)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)
                        }
                    }
                    if today.count > 2 {
                        Text("+\(today.count - 2) more")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                    } else if today.isEmpty {
                        Text("No events today")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)

        case "calendar.weekStrip":
            let cal = Calendar.current
            let start = cal.startOfDay(for: Date())
            let allEvents = calendar.state.value ?? []
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { offset in
                    let day = cal.date(byAdding: .day, value: offset, to: start) ?? start
                    let hasEvents = allEvents.contains { cal.isDate($0.startDate, inSameDayAs: day) }
                    VStack(spacing: 3) {
                        Text(String(shortDay(day).prefix(1)))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                        Text("\(cal.component(.day, from: day))")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(offset == 0 ? TilebarTheme.activeBlue : Color.clear))
                        Circle()
                            .fill(hasEvents ? TilebarTheme.activeBlue : Color.clear)
                            .frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 8)

        case "calendar.nextMeeting":
            if let meeting = calendar.nextMeeting() {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(meeting.title)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        Text(timeString(meeting.startDate))
                            .font(theme.labelFont)
                            .foregroundStyle(theme.textSecondary)
                    }
                    Spacer()
                    if let url = meeting.meetingURL {
                        Button(action: { NSWorkspace.shared.open(url) }) {
                            Text("Join")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(Capsule().fill(TilebarTheme.positiveGreen))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
            } else {
                Label("No upcoming meeting", systemImage: "video.slash")
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.textSecondary)
            }

        case "calendar.meetingCenter":
            let meeting = calendar.nextMeeting()
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(meeting?.title ?? "Meeting Center")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Text(meeting.map { timeString($0.startDate) } ?? "Ready for calls")
                        .font(theme.labelFont)
                        .foregroundStyle(theme.textSecondary)
                }
                Spacer()
                Button(action: { audio.toggleMicMute() }) {
                    Circle()
                        .fill(audio.isMicMuted ? TilebarTheme.alertRed.opacity(0.25) : TilebarTheme.positiveGreen.opacity(0.25))
                        .frame(width: 30, height: 30)
                        .overlay(
                            Image(systemName: audio.isMicMuted ? "mic.slash.fill" : "mic.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(audio.isMicMuted ? TilebarTheme.alertRed : TilebarTheme.positiveGreen)
                        )
                }
                .buttonStyle(.plain)

                Button(action: {
                    if let url = meeting?.meetingURL { NSWorkspace.shared.open(url) }
                }) {
                    Text("Join")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(Capsule().fill(TilebarTheme.activeBlue))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)

        default:
            EmptyView()
        }
    }

    private var sevenDaysWeatherTile: some View {
        let days = weather.state.value?.daily ?? []
        return HStack(spacing: 4) {
            if days.isEmpty {
                ProgressView().controlSize(.small)
            } else {
                ForEach(days.prefix(7)) { day in
                    VStack(spacing: 4) {
                        Text(String(day.dayLabel.prefix(3)))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                        Image(systemName: day.symbolName)
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 13))
                        Text("\(Int(round(preferences.temperatureUnit == .celsius ? day.highC : day.highC * 9 / 5 + 32)))°")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 8)
    }

    private var progressMatrixTile: some View {
        let now = Date()
        let cal = Calendar.current
        let (title, pct): (String, Double) = {
            switch kind {
            case "calendar.dayProgress":
                let secs = now.timeIntervalSince(cal.startOfDay(for: now))
                return ("Day", min(1, secs / 86400.0))
            case "calendar.monthProgress":
                let day = Double(cal.component(.day, from: now))
                let range = Double(cal.range(of: .day, in: .month, for: now)?.count ?? 30)
                return ("Month", min(1, day / range))
            default:
                let day = Double(cal.ordinality(of: .day, in: .year, for: now) ?? 1)
                return ("Year", min(1, day / 365.0))
            }
        }()
        let totalDots = size == .s1 ? 25 : 40
        let filled = Int(round(pct * Double(totalDots)))
        let cols = size == .s1 ? 5 : 10

        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                Text("\(Int(round(pct * 100)))%")
                    .font(theme.monoFont(11, weight: .bold))
                    .foregroundStyle(theme.textPrimary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(4), spacing: 3), count: cols), spacing: 3) {
                ForEach(0..<totalDots, id: \.self) { i in
                    Circle()
                        .fill(i < filled ? theme.accentColor : Color.white.opacity(0.18))
                        .frame(width: 4, height: 4)
                }
            }
        }
        .padding(9)
    }

    private var remindersTile: some View {
        let items = reminders.state.value ?? []
        return VStack(alignment: .leading, spacing: 4) {
            if items.isEmpty {
                Label("All reminders done", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(TilebarTheme.positiveGreen)
            } else {
                ForEach(items.prefix(3)) { item in
                    Button(action: { reminders.toggleComplete(id: item.id) }) {
                        HStack(spacing: 6) {
                            Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 11))
                                .foregroundStyle(item.isCompleted ? TilebarTheme.positiveGreen : theme.textSecondary)
                            Text(item.title)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
    }

    private func shortDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "EEE"
        return f.string(from: date)
    }

    private func timeString(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }
}

// MARK: - Media & Photos Widgets

struct MediaAndPhotosTile: View {
    let kind: String
    let size: TileSize
    let theme: TilebarTheme
    @ObservedObject var nowPlaying: NowPlayingProvider
    @ObservedObject var interactive: InteractiveWidgetsStore
    let permissions: PermissionService
    @State private var recentPhoto: NSImage?

    var body: some View {
        switch kind {
        case "media.nowPlaying":
            let snap = nowPlaying.snapshot
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(colors: [TilebarTheme.activeBlue, TilebarTheme.darkModePurple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 44, height: 44)
                    .overlay(
                        Image(systemName: snap.isPlaying ? "waveform" : "music.note")
                            .font(.system(size: 18))
                            .foregroundStyle(.white)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text(snap.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(1)
                    Text(snap.artist)
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                    HStack(spacing: 12) {
                        Button(action: { nowPlaying.previousTrack() }) {
                            Image(systemName: "backward.fill").font(.system(size: 11))
                        }.buttonStyle(.plain)
                        Button(action: { nowPlaying.playPause() }) {
                            Image(systemName: snap.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 13))
                        }.buttonStyle(.plain)
                        Button(action: { nowPlaying.nextTrack() }) {
                            Image(systemName: "forward.fill").font(.system(size: 11))
                        }.buttonStyle(.plain)
                    }
                    .foregroundStyle(.white)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)

        case "media.nowPlayingMini":
            let snap = nowPlaying.snapshot
            ZStack {
                TileProgressRing(progress: max(0.05, snap.progress), color: TilebarTheme.activeBlue)
                    .frame(width: 52, height: 52)
                Button(action: { nowPlaying.playPause() }) {
                    Image(systemName: snap.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }

        case "media.nowPlayingBar":
            let snap = nowPlaying.snapshot
            VStack(spacing: 6) {
                HStack(spacing: 10) {
                    Image(systemName: "music.note")
                        .font(.system(size: 14))
                        .foregroundStyle(TilebarTheme.activeBlue)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(snap.title)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        Text(snap.artist)
                            .font(.system(size: 10.5))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    HStack(spacing: 10) {
                        Button(action: { nowPlaying.previousTrack() }) { Image(systemName: "backward.fill") }.buttonStyle(.plain)
                        Button(action: { nowPlaying.playPause() }) { Image(systemName: snap.isPlaying ? "pause.fill" : "play.fill") }.buttonStyle(.plain)
                        Button(action: { nowPlaying.nextTrack() }) { Image(systemName: "forward.fill") }.buttonStyle(.plain)
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
                }

                HStack(spacing: 6) {
                    Text(InteractiveWidgetsStore.formatClockDuration(snap.positionSeconds))
                        .font(theme.monoFont(9.5, weight: .regular))
                        .foregroundStyle(theme.textSecondary)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(TilebarTheme.ringTrack)
                            Capsule().fill(TilebarTheme.activeBlue).frame(width: max(4, geo.size.width * snap.progress))
                        }
                    }
                    .frame(height: 3.5)
                    Text(InteractiveWidgetsStore.formatClockDuration(snap.durationSeconds))
                        .font(theme.monoFont(9.5, weight: .regular))
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .padding(.horizontal, 12)

        case "photos.recentPhoto":
            if !permissions.status(for: .photos).isGranted {
                GrantAccessTileView(permission: .photos, permissions: permissions, theme: theme)
            } else {
                ZStack {
                    if let recentPhoto {
                        Image(nsImage: recentPhoto)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Image(systemName: "photo.fill")
                            .font(.system(size: 24))
                            .foregroundStyle(theme.textSecondary)
                    }
                }
                .onAppear(perform: loadLatestPhoto)
            }

        case "media.voiceMemo":
            if !permissions.status(for: .microphone).isGranted {
                GrantAccessTileView(permission: .microphone, permissions: permissions, theme: theme)
            } else {
                HStack(spacing: 10) {
                    Button(action: { interactive.toggleVoiceMemoRecording() }) {
                        Circle()
                            .fill(interactive.isRecordingMemo ? TilebarTheme.alertRed : Color.white.opacity(0.14))
                            .frame(width: 34, height: 34)
                            .overlay(
                                Image(systemName: interactive.isRecordingMemo ? "stop.fill" : "mic.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.white)
                            )
                    }
                    .buttonStyle(.plain)

                    HStack(alignment: .center, spacing: 3) {
                        ForEach(Array(interactive.memoLevels.enumerated()), id: \.offset) { _, level in
                            Capsule()
                                .fill(interactive.isRecordingMemo ? TilebarTheme.alertRed : Color.white.opacity(0.35))
                                .frame(width: 3, height: max(5, CGFloat(level) * 34))
                        }
                    }
                }
                .padding(.horizontal, 10)
            }

        default:
            EmptyView()
        }
    }

    private func loadLatestPhoto() {
        guard permissions.status(for: .photos).isGranted else { return }
        let opts = PHFetchOptions()
        opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        opts.fetchLimit = 1
        guard let asset = PHAsset.fetchAssets(with: .image, options: opts).firstObject else { return }
        PHImageManager.default().requestImage(
            for: asset,
            targetSize: CGSize(width: 240, height: 240),
            contentMode: .aspectFill,
            options: nil
        ) { img, _ in
            if let img {
                DispatchQueue.main.async { self.recentPhoto = img }
            }
        }
    }
}

// MARK: - Weather Widgets (All 8 variants)

struct WeatherTileView: View {
    let kind: String
    let size: TileSize
    let theme: TilebarTheme
    @ObservedObject var weather: WeatherProvider
    let preferences: TilebarPreferences

    var body: some View {
        switch weather.state {
        case .loading:
            SkeletonTileView(theme: theme)
        case .failed(let msg):
            ErrorTileView(message: msg, theme: theme) {
                weather.refreshIfNeeded(force: true)
            }
        case .loaded(let snap, _):
            loadedBody(snap)
        case .needsPermission(let perm):
            GrantAccessTileView(permission: perm, permissions: .shared, theme: theme)
        case .needsToken:
            EmptyView()
        }
    }

    @ViewBuilder
    private func loadedBody(_ snap: WeatherSnapshot) -> some View {
        switch kind {
        case "weather.today":
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(snap.city)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.textSecondary)
                        .lineLimit(1)
                    Text(snap.formattedTemp(preferences.temperatureUnit))
                        .font(theme.bigValueFont(compactScale: size == .s1 ? 0.85 : 1.0))
                        .foregroundStyle(theme.textPrimary)
                        .contentTransition(.numericText())
                    if size != .s1 {
                        Text(snap.conditionText)
                            .font(theme.labelFont)
                            .foregroundStyle(theme.textSecondary)
                    }
                }
                if size != .s1 {
                    Spacer()
                    Image(systemName: snap.symbolName)
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 28))
                }
            }
            .padding(.horizontal, 12)

        case "weather.details":
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: snap.symbolName).symbolRenderingMode(.multicolor)
                    Text(snap.formattedTemp(preferences.temperatureUnit))
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Spacer()
                }
                HStack(spacing: 10) {
                    Label(snap.formattedSpeed(preferences.speedUnit), systemImage: "wind")
                    Label(String(format: "%.1f mm", snap.precipitationMM), systemImage: "drop.fill")
                }
                .font(.system(size: 10.5))
                .foregroundStyle(theme.textSecondary)
            }
            .padding(.horizontal, 12)

        case "weather.forecast4":
            HStack(spacing: 6) {
                ForEach(snap.daily.prefix(4)) { day in
                    VStack(spacing: 3) {
                        Text(String(day.dayLabel.prefix(3)))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                        Image(systemName: day.symbolName)
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 14))
                        Text(formatTemp(day.highC))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 8)

        case "weather.todayForecast":
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(snap.formattedTemp(preferences.temperatureUnit))
                        .font(theme.bigValueFont(compactScale: 0.9))
                        .foregroundStyle(.white)
                    Text(snap.conditionText)
                        .font(theme.labelFont)
                        .foregroundStyle(theme.textSecondary)
                }
                Divider().frame(height: 44).background(Color.white.opacity(0.15))
                HStack(spacing: 6) {
                    ForEach(snap.daily.prefix(4)) { day in
                        VStack(spacing: 3) {
                            Text(String(day.dayLabel.prefix(3)))
                                .font(.system(size: 9.5))
                                .foregroundStyle(theme.textSecondary)
                            Image(systemName: day.symbolName)
                                .symbolRenderingMode(.multicolor)
                                .font(.system(size: 13))
                            Text(formatTemp(day.highC))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.horizontal, 12)

        case "weather.status":
            VStack(spacing: 3) {
                Image(systemName: snap.symbolName)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 22))
                Text(snap.formattedTemp(preferences.temperatureUnit))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(snap.conditionText)
                    .font(.system(size: 9.5))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
            }

        case "weather.hourly":
            HStack(spacing: 6) {
                ForEach(snap.hourly.prefix(5)) { pt in
                    VStack(spacing: 3) {
                        Text(pt.hourLabel)
                            .font(.system(size: 9.5))
                            .foregroundStyle(theme.textSecondary)
                        Image(systemName: pt.symbolName)
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 13))
                        Text(formatTemp(pt.tempC))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 8)

        case "weather.windCompass":
            ZStack {
                Circle()
                    .stroke(TilebarTheme.ringTrack, lineWidth: 2)
                    .frame(width: 56, height: 56)
                Image(systemName: "location.north.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(TilebarTheme.hydrationCyan)
                    .rotationEffect(.degrees(snap.windDirectionDegrees))
                    .offset(y: -14)
                VStack(spacing: 0) {
                    Text("\(Int(round(snap.windKmh)))")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(preferences.speedUnit.rawValue)
                        .font(.system(size: 8.5))
                        .foregroundStyle(theme.textSecondary)
                }
                .offset(y: 6)
            }

        case "weather.sunriseSunset":
            VStack(spacing: 6) {
                // Daylight arc
                ZStack {
                    Circle()
                        .trim(from: 0.5, to: 1.0)
                        .stroke(TilebarTheme.focusOrange, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .frame(width: 76, height: 76)
                        .offset(y: 18)
                    Image(systemName: "sun.max.fill")
                        .foregroundStyle(TilebarTheme.focusOrange)
                        .font(.system(size: 14))
                }
                .frame(height: 40)
                .clipped()
                HStack {
                    Label(shortTime(snap.sunrise), systemImage: "sunrise.fill")
                    Spacer()
                    Label(shortTime(snap.sunset), systemImage: "sunset.fill")
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(theme.textSecondary)
            }
            .padding(.horizontal, 12)

        default:
            EmptyView()
        }
    }

    private func formatTemp(_ c: Double) -> String {
        let v = preferences.temperatureUnit == .celsius ? c : (c * 9 / 5 + 32)
        return "\(Int(round(v)))°"
    }

    private func shortTime(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }
}

// MARK: - Shared Tile States (Skeleton, Grant Access, Connect, Error + Retry)

struct SkeletonTileView: View {
    let theme: TilebarTheme
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.14)).frame(width: 44, height: 10)
            RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.20)).frame(width: 72, height: 22)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct GrantAccessTileView: View {
    let permission: Permission
    let permissions: PermissionService
    let theme: TilebarTheme

    var body: some View {
        Button(action: { permissions.request(permission) }) {
            VStack(spacing: 4) {
                Image(systemName: permission.symbolName)
                    .font(.system(size: 16))
                    .foregroundStyle(TilebarTheme.focusOrange)
                Text("Grant \(permission.displayName)")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Grant \(permission.displayName) access")
    }
}

struct ErrorTileView: View {
    let message: String
    let theme: TilebarTheme
    let onRetry: () -> Void

    var body: some View {
        Button(action: onRetry) {
            VStack(spacing: 4) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(TilebarTheme.alertRed)
                Text(message)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(1)
                Text("Tap to retry")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(theme.accentColor)
            }
            .padding(6)
        }
        .buttonStyle(.plain)
    }
}

extension Color {
    init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else { return nil }
        self.init(
            red: Double((val >> 16) & 0xFF) / 255.0,
            green: Double((val >> 8) & 0xFF) / 255.0,
            blue: Double(val & 0xFF) / 255.0
        )
    }
}
