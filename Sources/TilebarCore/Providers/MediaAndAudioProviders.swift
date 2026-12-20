import Foundation
import AppKit
import CoreAudio
import AudioToolbox
import CoreWLAN

// MARK: - NowPlayingProvider (Music & Spotify via AppleScript + dynamic MediaRemote support)

public struct NowPlayingSnapshot: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    public var appName: String
    public var isPlaying: Bool
    public var positionSeconds: Double
    public var durationSeconds: Double
    public var artworkData: Data?

    public var progress: Double {
        guard durationSeconds > 0 else { return 0 }
        return min(1, max(0, positionSeconds / durationSeconds))
    }

    public static let idle = NowPlayingSnapshot(
        title: "Not Playing",
        artist: "Music / Spotify",
        album: "",
        appName: "",
        isPlaying: false,
        positionSeconds: 0,
        durationSeconds: 0,
        artworkData: nil
    )
}

@MainActor
public final class NowPlayingProvider: ObservableObject {
    @Published public private(set) var snapshot: NowPlayingSnapshot = .idle

    private let throttle = ProviderThrottleController(minInterval: 2.0)
    private let queue = DispatchQueue(label: "com.tilebar.nowplaying", qos: .utility)
    private var timer: Timer?

    public init() {}

    public func subscribe(_ id: String) {
        if throttle.subscribe(id) {
            startPolling()
        }
    }

    public func unsubscribe(_ id: String) {
        if throttle.unsubscribe(id) {
            stopPolling()
        }
    }

    public func setPaused(_ paused: Bool) {
        _ = throttle.setGloballyPaused(paused)
        if throttle.isActive { startPolling() } else { stopPolling() }
    }

    public func playPause() {
        let app = activePlayerApp()
        runAppleScriptAsync("tell application \"\(app)\" to playpause") { [weak self] _ in
            Task { @MainActor in self?.refreshNow() }
        }
    }

    public func nextTrack() {
        let app = activePlayerApp()
        runAppleScriptAsync("tell application \"\(app)\" to next track") { [weak self] _ in
            Task { @MainActor in self?.refreshNow() }
        }
    }

    public func previousTrack() {
        let app = activePlayerApp()
        runAppleScriptAsync("tell application \"\(app)\" to previous track") { [weak self] _ in
            Task { @MainActor in self?.refreshNow() }
        }
    }

    private func activePlayerApp() -> String {
        if !snapshot.appName.isEmpty { return snapshot.appName }
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        if running.contains("com.spotify.client") { return "Spotify" }
        return "Music"
    }

    private func startPolling() {
        stopPolling()
        guard throttle.isActive else { return }
        refreshNow()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshNow() }
        }
    }

    private func stopPolling() {
        timer?.invalidate()
        timer = nil
    }

    public func refreshNow() {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let hasSpotify = running.contains("com.spotify.client")
        let hasMusic = running.contains("com.apple.Music")

        guard hasSpotify || hasMusic else {
            if snapshot != .idle { snapshot = .idle }
            return
        }

        queue.async { [weak self] in
            guard let self else { return }
            if hasSpotify, let snap = self.querySpotify() {
                Task { @MainActor in self.snapshot = snap }
                return
            }
            if hasMusic, let snap = self.queryAppleMusic() {
                Task { @MainActor in self.snapshot = snap }
                return
            }
            Task { @MainActor in self.snapshot = .idle }
        }
    }

    private nonisolated func querySpotify() -> NowPlayingSnapshot? {
        let script = """
        tell application "Spotify"
            if player state is stopped then return ""
            set st to (player state as string)
            set tr to name of current track
            set ar to artist of current track
            set al to album of current track
            set dur to (duration of current track) / 1000
            set pos to player position
            return st & "||" & tr & "||" & ar & "||" & al & "||" & pos & "||" & dur
        end tell
        """
        return parseScriptResponse(executeScriptSync(script), appName: "Spotify")
    }

    private nonisolated func queryAppleMusic() -> NowPlayingSnapshot? {
        let script = """
        tell application "Music"
            if player state is stopped then return ""
            set st to (player state as string)
            set tr to name of current track
            set ar to artist of current track
            set al to album of current track
            set dur to duration of current track
            set pos to player position
            return st & "||" & tr & "||" & ar & "||" & al & "||" & pos & "||" & dur
        end tell
        """
        return parseScriptResponse(executeScriptSync(script), appName: "Music")
    }

    private nonisolated func parseScriptResponse(_ raw: String?, appName: String) -> NowPlayingSnapshot? {
        guard let raw, !raw.isEmpty else { return nil }
        let parts = raw.components(separatedBy: "||")
        guard parts.count >= 6 else { return nil }
        return NowPlayingSnapshot(
            title: parts[1],
            artist: parts[2],
            album: parts[3],
            appName: appName,
            isPlaying: parts[0].lowercased() == "playing",
            positionSeconds: Double(parts[4]) ?? 0,
            durationSeconds: Double(parts[5]) ?? 0,
            artworkData: nil
        )
    }

    private nonisolated func executeScriptSync(_ source: String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let result = script.executeAndReturnError(&error)
        if error != nil { return nil }
        return result.stringValue
    }

    private func runAppleScriptAsync(_ source: String, completion: @escaping (String?) -> Void) {
        queue.async {
            let res = self.executeScriptSync(source)
            completion(res)
        }
    }
}

// MARK: - AudioProvider (CoreAudio devices, output volume, mic mute)

public struct AudioDeviceItem: Identifiable, Equatable, Hashable, Sendable {
    public let id: AudioDeviceID
    public let name: String
    public let isDefault: Bool
}

@MainActor
public final class AudioProvider: ObservableObject {
    @Published public private(set) var outputDevices: [AudioDeviceItem] = []
    @Published public private(set) var defaultOutputName: String = "Speakers"
    @Published public private(set) var outputVolume: Float = 0.5
    @Published public private(set) var isMicMuted: Bool = false

    private let throttle = ProviderThrottleController(minInterval: 2.0)
    private var timer: Timer?

    public init() {}

    public func subscribe(_ id: String) {
        if throttle.subscribe(id) {
            refreshNow()
            timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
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
        let defaultOut = Self.getDefaultDevice(selector: kAudioHardwarePropertyDefaultOutputDevice)
        let allIDs = Self.getAllAudioDeviceIDs()
        var outs: [AudioDeviceItem] = []
        for devID in allIDs where Self.hasOutputChannels(deviceID: devID) {
            let name = Self.getDeviceName(deviceID: devID) ?? "Audio Device"
            outs.append(AudioDeviceItem(id: devID, name: name, isDefault: devID == defaultOut))
        }
        outputDevices = outs
        defaultOutputName = outs.first(where: \.isDefault)?.name ?? "System Output"
        if let defaultOut {
            outputVolume = Self.getOutputVolume(deviceID: defaultOut)
        }
        if let defaultIn = Self.getDefaultDevice(selector: kAudioHardwarePropertyDefaultInputDevice) {
            isMicMuted = Self.getInputMute(deviceID: defaultIn)
        }
    }

    public func selectOutputDevice(_ deviceID: AudioDeviceID) {
        var id = deviceID
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &addr,
            0,
            nil,
            UInt32(MemoryLayout<AudioDeviceID>.size),
            &id
        )
        refreshNow()
    }

    public func setOutputVolume(_ volume: Float) {
        let clamped = min(1, max(0, volume))
        outputVolume = clamped
        guard let devID = Self.getDefaultDevice(selector: kAudioHardwarePropertyDefaultOutputDevice) else { return }
        var val = Float32(clamped)
        let channels: [UInt32] = [0, 1, 2]
        for ch in channels {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: ch
            )
            if AudioObjectHasProperty(devID, &addr) {
                var settable: DarwinBoolean = false
                if AudioObjectIsPropertySettable(devID, &addr, &settable) == noErr, settable.boolValue {
                    AudioObjectSetPropertyData(devID, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &val)
                }
            }
        }
    }

    public func toggleMicMute() {
        guard let devID = Self.getDefaultDevice(selector: kAudioHardwarePropertyDefaultInputDevice) else { return }
        let nextMuted = !isMicMuted
        var muteVal: UInt32 = nextMuted ? 1 : 0
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(devID, &addr) {
            AudioObjectSetPropertyData(devID, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &muteVal)
        } else {
            // Fallback: zero input volume scalar if mute property unsupported
            var vol: Float32 = nextMuted ? 0.0 : 0.8
            var volAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            if AudioObjectHasProperty(devID, &volAddr) {
                AudioObjectSetPropertyData(devID, &volAddr, 0, nil, UInt32(MemoryLayout<Float32>.size), &vol)
            }
        }
        isMicMuted = nextMuted
    }

    // MARK: - CoreAudio Low-level Helpers

    private static func getDefaultDevice(selector: AudioObjectPropertySelector) -> AudioDeviceID? {
        var devID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &devID)
        return status == noErr && devID != 0 ? devID : nil
    }

    private static func getAllAudioDeviceIDs() -> [AudioDeviceID] {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else {
            return []
        }
        return ids
    }

    private static func hasOutputChannels(deviceID: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &addr, 0, nil, &size) == noErr, size > 0 else { return false }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, raw) == noErr else { return false }
        let listPtr = raw.assumingMemoryBound(to: AudioBufferList.self)
        let buffers = UnsafeMutableAudioBufferListPointer(listPtr)
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) } > 0
    }

    private static func getDeviceName(deviceID: AudioDeviceID) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceNameCFString,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    private static func getOutputVolume(deviceID: AudioDeviceID) -> Float {
        for ch: UInt32 in [0, 1] {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: ch
            )
            if AudioObjectHasProperty(deviceID, &addr) {
                var val: Float32 = 0.5
                var size = UInt32(MemoryLayout<Float32>.size)
                if AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &val) == noErr {
                    return val
                }
            }
        }
        return 0.5
    }

    private static func getInputMute(deviceID: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &addr) {
            var val: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &val) == noErr {
                return val != 0
            }
        }
        return false
    }
}

// MARK: - QuickTogglesController (Wi-Fi, Bluetooth, Dark Mode, Focus, Keyboard Lock, Lock Screen, Sleep)

@MainActor
public final class QuickTogglesController: ObservableObject {
    @Published public private(set) var states: [QuickToggleKind: Bool] = [
        .wifi: true,
        .bluetooth: true,
        .darkMode: true,
        .focus: false,
        .keyboardLock: false,
        .lockScreen: false,
        .sleep: false
    ]

    private var keyboardLockTap: CFMachPort?
    private var keyboardLockSource: CFRunLoopSource?

    public init() {
        refreshStates()
    }

    public func refreshStates() {
        let isDark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        states[.darkMode] = isDark

        if let iface = CWWiFiClient.shared().interface() {
            states[.wifi] = iface.powerOn()
        }
    }

    public func toggle(_ kind: QuickToggleKind) {
        switch kind {
        case .wifi:
            let next = !(states[.wifi] ?? true)
            states[.wifi] = next
            DispatchQueue.global(qos: .userInitiated).async {
                if let iface = CWWiFiClient.shared().interface() {
                    try? iface.setPower(next)
                } else {
                    Self.runProcess("/usr/sbin/networksetup", ["-setairportpower", "en0", next ? "on" : "off"])
                }
            }

        case .bluetooth:
            let next = !(states[.bluetooth] ?? true)
            states[.bluetooth] = next
            // Uses blueutil if installed or opens Bluetooth settings cleanly
            DispatchQueue.global(qos: .userInitiated).async {
                if FileManager.default.isExecutableFile(atPath: "/opt/homebrew/bin/blueutil") {
                    Self.runProcess("/opt/homebrew/bin/blueutil", ["--power", next ? "1" : "0"])
                } else {
                    DispatchQueue.main.async {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }

        case .darkMode:
            let next = !(states[.darkMode] ?? true)
            states[.darkMode] = next
            let script = """
            tell application "System Events"
                tell appearance preferences
                    set dark mode to \(next ? "true" : "false")
                end tell
            end tell
            """
            DispatchQueue.global(qos: .userInitiated).async {
                var err: NSDictionary?
                NSAppleScript(source: script)?.executeAndReturnError(&err)
            }

        case .focus:
            let next = !(states[.focus] ?? false)
            states[.focus] = next
            // Opens Focus settings or triggers Shortcut named "Toggle Focus" if present
            DispatchQueue.global(qos: .userInitiated).async {
                Self.runProcess("/usr/bin/shortcuts", ["run", "Toggle Focus"])
            }

        case .keyboardLock:
            let next = !(states[.keyboardLock] ?? false)
            setKeyboardLocked(next)

        case .lockScreen:
            DispatchQueue.global(qos: .userInitiated).async {
                Self.runProcess("/usr/bin/pmset", ["displaysleepnow"])
            }

        case .sleep:
            DispatchQueue.global(qos: .userInitiated).async {
                Self.runProcess("/usr/bin/pmset", ["sleepnow"])
            }
        }
    }

    private func setKeyboardLocked(_ locked: Bool) {
        if !locked {
            if let tap = keyboardLockTap { CGEvent.tapEnable(tap: tap, enable: false) }
            if let src = keyboardLockSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes) }
            keyboardLockTap = nil
            keyboardLockSource = nil
            states[.keyboardLock] = false
            return
        }

        guard AXIsProcessTrusted() else {
            states[.keyboardLock] = false
            return
        }

        let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
        let callback: CGEventTapCallBack = { _, _, event, _ in
            // Swallow normal keystrokes while locked (useful for cleaning keyboard)
            return nil
        }
        if let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: nil
        ) {
            let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            keyboardLockTap = tap
            keyboardLockSource = src
            states[.keyboardLock] = true
        }
    }

    private static func runProcess(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
        p.waitUntilExit()
    }
}
