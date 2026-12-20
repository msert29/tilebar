import SwiftUI
import AppKit

public final class TilebarAppDelegate: NSObject, NSApplicationDelegate {
    @MainActor public var coordinator: TilebarCoordinator?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        Task { @MainActor in
            let coord = TilebarCoordinator()
            self.coordinator = coord
            coord.start()
        }
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@main
public struct TilebarApp: App {
    @NSApplicationDelegateAdaptor(TilebarAppDelegate.self) private var appDelegate

    public init() {}

    public var body: some Scene {
        Settings {
            if let coordinator = appDelegate.coordinator {
                TilebarSettingsView(coordinator: coordinator)
            } else {
                Text("Loading Tilebar Settings…")
                    .frame(width: 480, height: 320)
            }
        }
    }
}
