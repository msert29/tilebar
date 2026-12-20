import SwiftUI
import AppKit
import TilebarCore

/// Context menu action exposed by widgets for native NSMenu construction.
public struct MenuAction: Identifiable {
    public let id = UUID()
    public let title: String
    public let systemImage: String?
    public let action: () -> Void

    public init(title: String, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }
}

/// Core protocol matching Section 4 of the Tilebar specification.
public protocol DockWidget: Identifiable {
    static var kind: String { get }
    static var category: WidgetCategory { get }
    static var displayName: String { get }
    static var supportedSizes: [TileSize] { get }
    static var requiredPermissions: [Permission] { get }
    associatedtype Config: Codable & Equatable
    var config: Config { get set }
    @MainActor func body(size: TileSize) -> AnyView
    @MainActor func popover() -> AnyView?
    @MainActor func contextMenu() -> [MenuAction]
    @MainActor func configurationView() -> AnyView?
}

/// Metadata descriptor registered for every widget in the Tilebar gallery and runtime engine.
public struct WidgetDescriptor: Identifiable, Hashable {
    public var id: String { kind }
    public let kind: String
    public let displayName: String
    public let category: WidgetCategory
    public let symbolName: String
    public let supportedSizes: [TileSize]
    public let defaultSize: TileSize
    public let requiredPermissions: [Permission]
    public let connectedService: ConnectedService?
    public let keywords: [String]
    public let hasPopover: Bool
    public let requiresKeyboardFocus: Bool

    public init(
        kind: String,
        displayName: String,
        category: WidgetCategory,
        symbolName: String,
        supportedSizes: [TileSize] = [.s1, .s2],
        defaultSize: TileSize = .s1,
        requiredPermissions: [Permission] = [],
        connectedService: ConnectedService? = nil,
        keywords: [String] = [],
        hasPopover: Bool = false,
        requiresKeyboardFocus: Bool = false
    ) {
        self.kind = kind
        self.displayName = displayName
        self.category = category
        self.symbolName = symbolName
        self.supportedSizes = supportedSizes
        self.defaultSize = defaultSize
        self.requiredPermissions = requiredPermissions
        self.connectedService = connectedService
        self.keywords = keywords
        self.hasPopover = hasPopover
        self.requiresKeyboardFocus = requiresKeyboardFocus
    }
}

/// Concrete DockWidget adapter wrapping any WidgetInstance + Descriptor + TilebarCoordinator.
public struct StandardDockWidget: DockWidget {
    public static var kind: String { "tilebar.generic" }
    public static var category: WidgetCategory { .all }
    public static var displayName: String { "Widget" }
    public static var supportedSizes: [TileSize] { [.s1, .s2, .s3] }
    public static var requiredPermissions: [Permission] { [] }

    public var id: UUID { instance.id }
    public var instance: WidgetInstance
    public var config: WidgetConfigPayload
    public let descriptor: WidgetDescriptor
    private weak var coordinator: TilebarCoordinator?

    public init(instance: WidgetInstance, descriptor: WidgetDescriptor, coordinator: TilebarCoordinator) {
        self.instance = instance
        self.config = instance.config
        self.descriptor = descriptor
        self.coordinator = coordinator
    }

    @MainActor
    public func body(size: TileSize) -> AnyView {
        guard let coordinator else { return AnyView(EmptyView()) }
        return AnyView(
            WidgetTileContentRouter(
                instance: instance,
                descriptor: descriptor,
                size: size,
                coordinator: coordinator
            )
        )
    }

    @MainActor
    public func popover() -> AnyView? {
        guard descriptor.hasPopover, let coordinator else { return nil }
        return AnyView(
            WidgetPopoverContentRouter(
                instance: instance,
                descriptor: descriptor,
                coordinator: coordinator
            )
        )
    }

    @MainActor
    public func contextMenu() -> [MenuAction] {
        guard let coordinator else { return [] }
        return coordinator.widgetSpecificMenuActions(for: instance, descriptor: descriptor)
    }

    @MainActor
    public func configurationView() -> AnyView? {
        guard let coordinator else { return nil }
        return AnyView(
            WidgetCustomizeFormView(
                instance: instance,
                descriptor: descriptor,
                coordinator: coordinator
            )
        )
    }
}
