import SwiftUI
import TilebarCore

// MARK: - Clocks & Time Tiles

struct ClockTimeTile: View {
    let kind: String
    let size: TileSize
    let theme: TilebarTheme
    @ObservedObject var clock: ClockTicker
    @ObservedObject var weather: WeatherProvider
    let preferences: TilebarPreferences

    var body: some View {
        let now = clock.now
        switch kind {
        case "clock.time":
            VStack(spacing: 2) {
                Text(formatTime(now, seconds: false))
                    .font(theme.bigValueFont(compactScale: size == .s1 ? 0.72 : 1.0))
                    .foregroundStyle(theme.textPrimary)
                    .contentTransition(.numericText())
                    .monospacedDigit()
                if theme.preferences.showTileLabels {
                    Text(formatWeekday(now))
                        .font(theme.labelFont)
                        .foregroundStyle(theme.textSecondary)
                }
            }

        case "clock.timeSeconds":
            VStack(spacing: 2) {
                Text(formatTime(now, seconds: true))
                    .font(theme.monoFont(size == .s1 ? 16 : 24, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .contentTransition(.numericText())
                if theme.preferences.showTileLabels {
                    Text(formatShortDate(now))
                        .font(theme.labelFont)
                        .foregroundStyle(theme.textSecondary)
                }
            }

        case "clock.timeDate":
            VStack(alignment: .leading, spacing: 3) {
                Text(formatWeekday(now).uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(TilebarTheme.activeBlue)
                Text(formatTime(now, seconds: false))
                    .font(theme.bigValueFont(compactScale: 0.96))
                    .foregroundStyle(theme.textPrimary)
                    .contentTransition(.numericText())
                    .monospacedDigit()
                Text(formatShortDate(now))
                    .font(theme.labelFont)
                    .foregroundStyle(theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)

        case "clock.flip":
            FlipClockTileView(now: now, theme: theme)

        case "clock.analogMinimal":
            AnalogClockView(now: now, style: .minimal)
                .padding(10)

        case "clock.analogClassic":
            AnalogClockView(now: now, style: .classicLight)
                .padding(8)

        case "clock.analogClassicDark":
            AnalogClockView(now: now, style: .classicDark)
                .padding(8)

        case "clock.worldClock":
            WorldClockTileView(now: now, theme: theme)

        case "clock.worldTime":
            let utc = TimeZone(identifier: "UTC") ?? .current
            VStack(spacing: 3) {
                Text("UTC")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(theme.textSecondary)
                Text(formatTime(now, seconds: false, timeZone: utc))
                    .font(theme.monoFont(18, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .contentTransition(.numericText())
            }

        case "clock.todayWeather":
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(formatWeekday(now).uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(TilebarTheme.alertRed)
                    Text("\(Calendar.current.component(.day, from: now))")
                        .font(theme.bigValueFont(compactScale: 1.0))
                        .foregroundStyle(theme.textPrimary)
                }
                Spacer()
                if let w = weather.state.value {
                    VStack(alignment: .trailing, spacing: 2) {
                        Image(systemName: w.symbolName)
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 18))
                        Text(w.formattedTemp(preferences.temperatureUnit))
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(theme.textPrimary)
                    }
                } else {
                    Image(systemName: "cloud.sun.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(theme.textSecondary)
                }
            }
            .padding(.horizontal, 12)

        case "clock.date":
            VStack(spacing: 1) {
                Text(formatMonthShort(now).uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(TilebarTheme.alertRed)
                Text("\(Calendar.current.component(.day, from: now))")
                    .font(theme.bigValueFont(compactScale: 1.0))
                    .foregroundStyle(theme.textPrimary)
                Text(formatWeekdayShort(now))
                    .font(theme.labelFont)
                    .foregroundStyle(theme.textSecondary)
            }

        case "clock.dayNumber":
            let dayOfYear = Calendar.current.ordinality(of: .day, in: .year, for: now) ?? 1
            VStack(spacing: 2) {
                Text("DAY")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(theme.textSecondary)
                Text("\(dayOfYear)")
                    .font(theme.bigValueFont(compactScale: 0.92))
                    .foregroundStyle(theme.textPrimary)
                    .contentTransition(.numericText())
                Text("/ 365")
                    .font(.system(size: 10))
                    .foregroundStyle(theme.textSecondary)
            }

        default:
            Text(formatTime(now, seconds: false))
                .font(theme.bigValueFont())
                .foregroundStyle(theme.textPrimary)
        }
    }

    private func formatTime(_ date: Date, seconds: Bool, timeZone: TimeZone = .current) -> String {
        let fmt = DateFormatter()
        fmt.timeZone = timeZone
        fmt.dateFormat = seconds ? "HH:mm:ss" : "HH:mm"
        return fmt.string(from: date)
    }

    private func formatWeekday(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "EEEE"
        return fmt.string(from: date)
    }

    private func formatWeekdayShort(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "EEE"
        return fmt.string(from: date)
    }

    private func formatMonthShort(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "MMM"
        return fmt.string(from: date)
    }

    private func formatShortDate(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "MMM d, yyyy"
        return fmt.string(from: date)
    }
}

private struct FlipClockTileView: View {
    let now: Date
    let theme: TilebarTheme

    var body: some View {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: now)
        let h = String(format: "%02d", comps.hour ?? 0)
        let m = String(format: "%02d", comps.minute ?? 0)
        HStack(spacing: 6) {
            flapCard(h)
            Text(":")
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(theme.textSecondary)
            flapCard(m)
        }
        .padding(.horizontal, 10)
    }

    private func flapCard(_ text: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.black.opacity(0.55))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                )
            Text(text)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .contentTransition(.numericText())
            Rectangle()
                .fill(Color.black.opacity(0.55))
                .frame(height: 1.5)
        }
        .frame(width: 58, height: 56)
    }
}

private enum AnalogClockStyle {
    case minimal
    case classicLight
    case classicDark
}

private struct AnalogClockView: View {
    let now: Date
    let style: AnalogClockStyle

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let comps = Calendar.current.dateComponents([.hour, .minute, .second], from: now)
            let sec = Double(comps.second ?? 0)
            let min = Double(comps.minute ?? 0) + sec / 60.0
            let hr = Double((comps.hour ?? 0) % 12) + min / 60.0

            let bg: Color = style == .classicLight ? .white : (style == .classicDark ? Color(white: 0.1) : Color.clear)
            let fg: Color = style == .classicLight ? .black : .white

            ZStack {
                Circle()
                    .fill(bg)
                    .overlay(Circle().stroke(fg.opacity(style == .minimal ? 0.35 : 0.2), lineWidth: 1.5))

                // Hour ticks
                ForEach(0..<12, id: \.self) { i in
                    Rectangle()
                        .fill(fg.opacity(i % 3 == 0 ? 0.85 : 0.35))
                        .frame(width: i % 3 == 0 ? 1.5 : 1, height: i % 3 == 0 ? 5 : 3)
                        .offset(y: -(side / 2 - 5))
                        .rotationEffect(.degrees(Double(i) * 30))
                }

                // Hour hand
                Capsule()
                    .fill(fg)
                    .frame(width: 2.5, height: side * 0.26)
                    .offset(y: -side * 0.13)
                    .rotationEffect(.degrees(hr * 30))

                // Minute hand
                Capsule()
                    .fill(fg)
                    .frame(width: 1.8, height: side * 0.36)
                    .offset(y: -side * 0.18)
                    .rotationEffect(.degrees(min * 6))

                // Second hand
                Capsule()
                    .fill(TilebarTheme.focusOrange)
                    .frame(width: 1, height: side * 0.40)
                    .offset(y: -side * 0.16)
                    .rotationEffect(.degrees(sec * 6))

                Circle()
                    .fill(TilebarTheme.focusOrange)
                    .frame(width: 4, height: 4)
            }
            .frame(width: side, height: side)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

private struct WorldClockTileView: View {
    let now: Date
    let theme: TilebarTheme

    private let cities: [(String, String)] = [
        ("NYC", "America/New_York"),
        ("LON", "Europe/London"),
        ("TYO", "Asia/Tokyo")
    ]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(cities, id: \.0) { code, tzID in
                let tz = TimeZone(identifier: tzID) ?? .current
                let offsetHrs = (tz.secondsFromGMT(for: now) - TimeZone.current.secondsFromGMT(for: now)) / 3600
                VStack(spacing: 2) {
                    Text(code)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(theme.textSecondary)
                    Text(formatCityTime(now, tz: tz))
                        .font(theme.monoFont(12.5, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    Text(offsetHrs == 0 ? "Local" : (offsetHrs > 0 ? "+\(offsetHrs)h" : "\(offsetHrs)h"))
                        .font(.system(size: 9.5))
                        .foregroundStyle(theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 8)
    }

    private func formatCityTime(_ date: Date, tz: TimeZone) -> String {
        let fmt = DateFormatter()
        fmt.timeZone = tz
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }
}

// MARK: - Timers, Pomodoro, Posture & Drink Water Tiles

struct TimerAndHealthTile: View {
    let kind: String
    let size: TileSize
    let theme: TilebarTheme
    @ObservedObject var store: InteractiveWidgetsStore

    var body: some View {
        switch kind {
        case "clock.stopwatch":
            VStack(spacing: 4) {
                Text(InteractiveWidgetsStore.formatClockDuration(store.stopwatchElapsed))
                    .font(theme.monoFont(size == .s1 ? 16 : 22, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .contentTransition(.numericText())
                HStack(spacing: 8) {
                    Button(action: { store.toggleStopwatch() }) {
                        Image(systemName: store.stopwatchRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(TilebarTheme.activeBlue))
                    }
                    .buttonStyle(.plain)
                    Button(action: { store.resetStopwatch() }) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(theme.textSecondary)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(Color.white.opacity(0.1)))
                    }
                    .buttonStyle(.plain)
                }
            }

        case "clock.timer":
            let progress = store.timerDuration > 0 ? (1 - store.timerRemaining / store.timerDuration) : 0
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    Text(InteractiveWidgetsStore.formatClockDuration(store.timerRemaining))
                        .font(theme.monoFont(size == .s1 ? 15 : 22, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .contentTransition(.numericText())
                    Button(action: { store.toggleTimer() }) {
                        Image(systemName: store.timerRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(TilebarTheme.activeBlue))
                    }
                    .buttonStyle(.plain)
                }
                // Progress underline (§5)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(TilebarTheme.ringTrack)
                        Capsule()
                            .fill(TilebarTheme.activeBlue)
                            .frame(width: max(4, geo.size.width * progress))
                    }
                }
                .frame(height: 4)
            }
            .padding(.horizontal, 12)

        case "clock.pomodoro":
            let progress = store.pomodoroDuration > 0 ? (1 - store.pomodoroRemaining / store.pomodoroDuration) : 0
            ZStack {
                RoundedRectangle(cornerRadius: theme.tileRadius - 2, style: .continuous)
                    .stroke(TilebarTheme.ringTrack, lineWidth: 3)
                RoundedRectangle(cornerRadius: theme.tileRadius - 2, style: .continuous)
                    .trim(from: 0, to: min(1, max(0.05, progress)))
                    .stroke(TilebarTheme.alertRed, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 3) {
                    Text(store.pomodoroIsBreak ? "Break" : "Focus \(store.pomodoroSession)/\(store.pomodoroTotalSessions)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(TilebarTheme.alertRed)
                    Text(InteractiveWidgetsStore.formatClockDuration(store.pomodoroRemaining))
                        .font(theme.monoFont(size == .s1 ? 14 : 20, weight: .bold))
                        .foregroundStyle(theme.textPrimary)
                        .contentTransition(.numericText())
                    HStack(spacing: 8) {
                        Button(action: { store.togglePomodoro() }) {
                            Image(systemName: store.pomodoroRunning ? "pause.fill" : "play.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                        Button(action: { store.skipPomodoro() }) {
                            Image(systemName: "forward.end.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(theme.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(6)
            }
            .padding(2)

        case "clock.posture":
            let progress = store.postureInterval > 0 ? (store.postureRemaining / store.postureInterval) : 1
            ZStack {
                RoundedRectangle(cornerRadius: theme.tileRadius - 2, style: .continuous)
                    .stroke(TilebarTheme.ringTrack, lineWidth: 3)
                RoundedRectangle(cornerRadius: theme.tileRadius - 2, style: .continuous)
                    .trim(from: 0, to: min(1, max(0.05, progress)))
                    .stroke(TilebarTheme.darkModePurple, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 2) {
                    Image(systemName: "figure.stand")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(TilebarTheme.darkModePurple)
                    Text(InteractiveWidgetsStore.formatClockDuration(store.postureRemaining))
                        .font(theme.monoFont(12, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                    if theme.preferences.showTileLabels {
                        Text("Posture")
                            .font(.system(size: 9.5))
                            .foregroundStyle(theme.textSecondary)
                    }
                }
            }
            .padding(2)
            .onTapGesture { store.resetPosture() }

        case "clock.drinkWater":
            let fillFraction = store.waterInterval > 0 ? max(0.12, store.waterRemaining / store.waterInterval) : 0.5
            ZStack(alignment: .bottom) {
                GeometryReader { geo in
                    VStack {
                        Spacer(minLength: 0)
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [TilebarTheme.hydrationCyan.opacity(0.50), TilebarTheme.hydrationCyan.opacity(0.22)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(height: geo.size.height * fillFraction)
                    }
                }
                VStack(spacing: 2) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(TilebarTheme.hydrationCyan)
                    Text("\(Int(ceil(store.waterRemaining / 60)))m")
                        .font(theme.monoFont(14, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                    Text("\(store.waterCupsToday) cups")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(theme.textSecondary)
                }
                .padding(.bottom, 10)
            }
            .onTapGesture { store.logDrinkWater() }

        default:
            EmptyView()
        }
    }
}
