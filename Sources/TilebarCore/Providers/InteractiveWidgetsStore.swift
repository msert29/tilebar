import Foundation
import AppKit
import AVFoundation

/// Local interactive state for utility widgets (Timers, Pomodoro, Posture, Drink Water,
/// File Shelf, Quick Notes, Color Swatches, Clipboard, Voice Memo, Mail Unread).
@MainActor
public final class InteractiveWidgetsStore: ObservableObject {
    // Stopwatch
    @Published public var stopwatchElapsed: TimeInterval = 0
    @Published public var stopwatchRunning: Bool = false
    private var stopwatchStart: Date?

    // Countdown Timer
    @Published public var timerDuration: TimeInterval = 300 // 5 min
    @Published public var timerRemaining: TimeInterval = 300
    @Published public var timerRunning: Bool = false

    // Pomodoro ("Focus 2/4", red ring)
    @Published public var pomodoroSession: Int = 1
    @Published public var pomodoroTotalSessions: Int = 4
    @Published public var pomodoroIsBreak: Bool = false
    @Published public var pomodoroDuration: TimeInterval = 25 * 60
    @Published public var pomodoroRemaining: TimeInterval = 25 * 60
    @Published public var pomodoroRunning: Bool = false

    // Posture reminder (purple ring)
    @Published public var postureInterval: TimeInterval = 30 * 60
    @Published public var postureRemaining: TimeInterval = 30 * 60
    @Published public var postureRunning: Bool = true

    // Drink Water (animated cyan fill)
    @Published public var waterInterval: TimeInterval = 45 * 60
    @Published public var waterRemaining: TimeInterval = 45 * 60
    @Published public var waterCupsToday: Int = 3

    // File Shelf (dropped URLs held temporarily)
    @Published public var shelfFiles: [URL] = []

    // Quick Notes
    @Published public var quickNoteText: String = "Ship Tilebar v1\nReview PRs\nSync with design"

    // Color Picker recent swatches
    @Published public var recentColorHexes: [String] = ["#0A84FF", "#34C759", "#BF5AF2", "#FF9F0A"]

    // Clipboard latest preview
    @Published public var latestClipboardText: String = ""
    private var lastPBChangeCount: Int = NSPasteboard.general.changeCount

    // Mail unread (optional AppleScript)
    @Published public var mailUnreadCount: Int?
    @Published public var latestMailSubject: String = "Open Mail"

    // Voice Memo recording
    @Published public var isRecordingMemo: Bool = false
    @Published public var memoLevels: [Float] = Array(repeating: 0.15, count: 14)
    @Published public var lastMemoURL: URL?
    private var audioRecorder: AVAudioRecorder?

    public init() {
        latestClipboardText = NSPasteboard.general.string(forType: .string) ?? "Clipboard empty"
    }

    public func tickOneSecond() {
        // Stopwatch
        if stopwatchRunning, let start = stopwatchStart {
            stopwatchElapsed = Date().timeIntervalSince(start)
        }

        // Countdown Timer
        if timerRunning {
            timerRemaining = max(0, timerRemaining - 1)
            if timerRemaining == 0 {
                timerRunning = false
                NSSound.beep()
            }
        }

        // Pomodoro
        if pomodoroRunning {
            pomodoroRemaining = max(0, pomodoroRemaining - 1)
            if pomodoroRemaining == 0 {
                advancePomodoroPhase()
                NSSound.beep()
            }
        }

        // Posture
        if postureRunning {
            postureRemaining = max(0, postureRemaining - 1)
            if postureRemaining == 0 {
                postureRemaining = postureInterval
                NSSound.beep()
            }
        }

        // Water
        waterRemaining = max(0, waterRemaining - 1)

        // Clipboard lightweight check
        let pb = NSPasteboard.general
        if pb.changeCount != lastPBChangeCount {
            lastPBChangeCount = pb.changeCount
            if let str = pb.string(forType: .string), !str.isEmpty {
                latestClipboardText = str
            }
        }

        // Voice memo live meter
        if isRecordingMemo, let rec = audioRecorder {
            rec.updateMeters()
            let power = rec.averagePower(forChannel: 0) // -160 ... 0 dB
            let normalized = max(0.08, min(1.0, (power + 50.0) / 50.0))
            memoLevels.removeFirst()
            memoLevels.append(normalized)
        }
    }

    // MARK: - Actions

    public func toggleStopwatch() {
        if stopwatchRunning {
            stopwatchRunning = false
        } else {
            stopwatchStart = Date().addingTimeInterval(-stopwatchElapsed)
            stopwatchRunning = true
        }
    }

    public func resetStopwatch() {
        stopwatchRunning = false
        stopwatchElapsed = 0
        stopwatchStart = nil
    }

    public func toggleTimer() {
        if timerRemaining <= 0 { timerRemaining = timerDuration }
        timerRunning.toggle()
    }

    public func setTimerDuration(minutes: Int) {
        timerDuration = TimeInterval(max(1, minutes) * 60)
        timerRemaining = timerDuration
        timerRunning = false
    }

    public func togglePomodoro() {
        pomodoroRunning.toggle()
    }

    public func skipPomodoro() {
        advancePomodoroPhase()
    }

    private func advancePomodoroPhase() {
        if pomodoroIsBreak {
            pomodoroIsBreak = false
            pomodoroSession = pomodoroSession >= pomodoroTotalSessions ? 1 : pomodoroSession + 1
            pomodoroDuration = 25 * 60
        } else {
            pomodoroIsBreak = true
            pomodoroDuration = 5 * 60
        }
        pomodoroRemaining = pomodoroDuration
    }

    public func resetPosture() {
        postureRemaining = postureInterval
    }

    public func logDrinkWater() {
        waterCupsToday += 1
        waterRemaining = waterInterval
    }

    public func setWaterInterval(minutes: Int) {
        waterInterval = TimeInterval(max(5, minutes) * 60)
        waterRemaining = waterInterval
    }

    public func addShelfFiles(_ urls: [URL]) {
        for url in urls where !shelfFiles.contains(url) {
            shelfFiles.append(url)
        }
    }

    public func removeShelfFile(_ url: URL) {
        shelfFiles.removeAll { $0 == url }
    }

    public func pickColor() {
        let sampler = NSColorSampler()
        sampler.show { [weak self] color in
            guard let rgb = color?.usingColorSpace(.sRGB) else { return }
            let hex = String(
                format: "#%02X%02X%02X",
                Int(round(rgb.redComponent * 255)),
                Int(round(rgb.greenComponent * 255)),
                Int(round(rgb.blueComponent * 255))
            )
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(hex, forType: .string)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.recentColorHexes.removeAll { $0 == hex }
                self.recentColorHexes.insert(hex, at: 0)
                if self.recentColorHexes.count > 8 { self.recentColorHexes.removeLast() }
            }
        }
    }

    public func toggleVoiceMemoRecording() {
        if isRecordingMemo {
            audioRecorder?.stop()
            audioRecorder = nil
            isRecordingMemo = false
            return
        }

        let dir = ProfileStore.defaultBaseDirectory.appendingPathComponent("VoiceMemos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let outURL = dir.appendingPathComponent("Memo-\(Int(Date().timeIntervalSince1970)).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        if let rec = try? AVAudioRecorder(url: outURL, settings: settings) {
            rec.isMeteringEnabled = true
            rec.record()
            audioRecorder = rec
            lastMemoURL = outURL
            isRecordingMemo = true
        }
    }

    public func refreshMailUnread() {
        let running = NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == "com.apple.mail" }
        guard running else { return }
        DispatchQueue.global(qos: .utility).async {
            let script = """
            tell application "Mail"
                set uCount to unread count of inbox
                set subj to ""
                if (count of messages of inbox) > 0 then
                    set subj to subject of message 1 of inbox
                end if
                return (uCount as string) & "||" & subj
            end tell
            """
            var err: NSDictionary?
            let raw = NSAppleScript(source: script)?.executeAndReturnError(&err).stringValue
            guard err == nil, let raw else { return }
            let parts = raw.components(separatedBy: "||")
            let count = Int(parts.first ?? "") ?? 0
            let subj = parts.count > 1 && !parts[1].isEmpty ? parts[1] : "Inbox"
            Task { @MainActor in
                self.mailUnreadCount = count
                self.latestMailSubject = subj
            }
        }
    }

    public static func formatClockDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
