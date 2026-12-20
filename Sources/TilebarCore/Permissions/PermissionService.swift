import Foundation
import AppKit
import EventKit
import Photos
import AVFoundation
import Contacts
import CoreLocation
import ApplicationServices
import CoreGraphics

/// Tracks macOS privacy permission states without EVER prompting on app launch (§7).
/// Requests happen strictly on demand when the user clicks "Grant access" on a tile or in Privacy Settings.
@MainActor
public final class PermissionService: ObservableObject {
    public static let shared = PermissionService()

    @Published public private(set) var statuses: [Permission: PermissionStatus] = [:]
    private var appActiveObserver: NSObjectProtocol?
    private let locationManager = CLLocationManager()
    private var locationDelegate: PermissionLocationDelegate?
    private let eventStore = EKEventStore()

    public init(autoObserveActivation: Bool = true) {
        let delegate = PermissionLocationDelegate { [weak self] in
            Task { @MainActor in
                self?.refreshAll()
            }
        }
        self.locationDelegate = delegate
        self.locationManager.delegate = delegate
        refreshAll()
        if autoObserveActivation {
            appActiveObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.refreshAll()
                }
            }
        }
    }

    deinit {
        if let appActiveObserver {
            NotificationCenter.default.removeObserver(appActiveObserver)
        }
    }

    public func status(for permission: Permission) -> PermissionStatus {
        statuses[permission] ?? .notDetermined
    }

    public func areGranted(_ permissions: [Permission]) -> Bool {
        permissions.allSatisfy { status(for: $0).isGranted }
    }

    public func firstMissingPermission(in permissions: [Permission]) -> Permission? {
        permissions.first { !status(for: $0).isGranted }
    }

    /// Reads current OS authorization statuses without triggering any system prompts.
    public func refreshAll() {
        var next: [Permission: PermissionStatus] = [:]
        next[.accessibility] = AXIsProcessTrusted() ? .granted : .notDetermined
        next[.screenRecording] = CGPreflightScreenCaptureAccess() ? .granted : .notDetermined
        next[.calendar] = mapEventKitStatus(EKEventStore.authorizationStatus(for: .event))
        next[.reminders] = mapEventKitStatus(EKEventStore.authorizationStatus(for: .reminder))
        next[.contacts] = mapContactsStatus(CNContactStore.authorizationStatus(for: .contacts))
        next[.photos] = mapPhotosStatus(PHPhotoLibrary.authorizationStatus(for: .readWrite))
        next[.microphone] = mapMicrophoneStatus(AVCaptureDevice.authorizationStatus(for: .audio))
        next[.location] = mapLocationStatus(locationManager.authorizationStatus)
        // Automation has no non-prompting query API on macOS; preserve last known or mark ready-on-demand
        next[.automation] = statuses[.automation] ?? .notDetermined
        if next != statuses {
            statuses = next
        }
    }

    /// Allows tests and live transitions to update a permission state cleanly.
    public func overrideStatus(_ status: PermissionStatus, for permission: Permission) {
        statuses[permission] = status
    }

    /// Requests the system permission dialog on demand, or opens the matching System Settings pane if previously denied.
    public func request(_ permission: Permission) {
        refreshAll()
        let current = status(for: permission)
        if current == .denied || current == .restricted {
            openSystemSettings(for: permission)
            return
        }

        // Bring app briefly to foreground so macOS displays TCC permission sheets above other apps
        NSApp.activate(ignoringOtherApps: true)

        switch permission {
        case .accessibility:
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
            openSystemSettings(for: .accessibility)

        case .screenRecording:
            _ = CGRequestScreenCaptureAccess()
            openSystemSettings(for: .screenRecording)

        case .calendar:
            Task { @MainActor in
                do {
                    let granted = try await self.eventStore.requestFullAccessToEvents()
                    self.statuses[.calendar] = granted ? .granted : .denied
                    if !granted {
                        self.openSystemSettings(for: .calendar)
                    }
                } catch {
                    self.refreshAll()
                    if !self.status(for: .calendar).isGranted {
                        self.openSystemSettings(for: .calendar)
                    }
                }
            }

        case .reminders:
            Task { @MainActor in
                do {
                    let granted = try await self.eventStore.requestFullAccessToReminders()
                    self.statuses[.reminders] = granted ? .granted : .denied
                    if !granted {
                        self.openSystemSettings(for: .reminders)
                    }
                } catch {
                    self.refreshAll()
                    if !self.status(for: .reminders).isGranted {
                        self.openSystemSettings(for: .reminders)
                    }
                }
            }

        case .contacts:
            CNContactStore().requestAccess(for: .contacts) { granted, _ in
                Task { @MainActor in
                    self.statuses[.contacts] = granted ? .granted : .denied
                    if !granted { self.openSystemSettings(for: .contacts) }
                }
            }

        case .photos:
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { auth in
                Task { @MainActor in
                    let mapped = self.mapPhotosStatus(auth)
                    self.statuses[.photos] = mapped
                    if !mapped.isGranted { self.openSystemSettings(for: .photos) }
                }
            }

        case .microphone:
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                Task { @MainActor in
                    self.statuses[.microphone] = granted ? .granted : .denied
                    if !granted { self.openSystemSettings(for: .microphone) }
                }
            }

        case .location:
            locationManager.requestWhenInUseAuthorization()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.refreshAll()
            }

        case .automation:
            openSystemSettings(for: .automation)
        }
    }

    public func openSystemSettings(for permission: Permission) {
        if let url = permission.systemSettingsURL {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Mappers

    private func mapEventKitStatus(_ raw: EKAuthorizationStatus) -> PermissionStatus {
        switch raw {
        case .fullAccess, .writeOnly: return .granted
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    private func mapContactsStatus(_ raw: CNAuthorizationStatus) -> PermissionStatus {
        switch raw {
        case .authorized: return .granted
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    private func mapPhotosStatus(_ raw: PHAuthorizationStatus) -> PermissionStatus {
        switch raw {
        case .authorized, .limited: return .granted
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    private func mapMicrophoneStatus(_ raw: AVAuthorizationStatus) -> PermissionStatus {
        switch raw {
        case .authorized: return .granted
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    private func mapLocationStatus(_ raw: CLAuthorizationStatus) -> PermissionStatus {
        switch raw {
        case .authorizedAlways, .authorized: return .granted
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }
}

private final class PermissionLocationDelegate: NSObject, CLLocationManagerDelegate {
    private let onChange: @Sendable () -> Void

    init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        onChange()
    }
}
