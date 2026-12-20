import Foundation

/// Tracks subscriber counts, display sleep/hide pause state, and minimum refresh throttling
/// so shared data providers stay at <1% average CPU and never poll when unused.
public final class ProviderThrottleController {
    public private(set) var subscriberIDs: Set<String> = []
    public private(set) var isGloballyPaused: Bool = false
    public private(set) var lastRefreshDates: [String: Date] = [:]
    public let minInterval: TimeInterval

    public var isActive: Bool {
        !subscriberIDs.isEmpty && !isGloballyPaused
    }

    public var subscriberCount: Int {
        subscriberIDs.count
    }

    public init(minInterval: TimeInterval = 1.0) {
        self.minInterval = minInterval
    }

    @discardableResult
    public func subscribe(_ id: String) -> Bool {
        let wasActive = isActive
        subscriberIDs.insert(id)
        return !wasActive && isActive
    }

    @discardableResult
    public func unsubscribe(_ id: String) -> Bool {
        let wasActive = isActive
        subscriberIDs.remove(id)
        return wasActive && !isActive
    }

    @discardableResult
    public func setGloballyPaused(_ paused: Bool) -> Bool {
        let wasActive = isActive
        isGloballyPaused = paused
        return wasActive != isActive
    }

    public func shouldRefresh(key: String = "default", now: Date = Date(), overrideInterval: TimeInterval? = nil) -> Bool {
        guard isActive else { return false }
        let interval = overrideInterval ?? minInterval
        guard let last = lastRefreshDates[key] else {
            return true
        }
        return now.timeIntervalSince(last) >= interval
    }

    public func recordRefresh(key: String = "default", at date: Date = Date()) {
        lastRefreshDates[key] = date
    }

    public func resetThrottle(key: String? = nil) {
        if let key {
            lastRefreshDates.removeValue(forKey: key)
        } else {
            lastRefreshDates.removeAll()
        }
    }
}

/// Isolated load state per provider or connected widget so one failing source never affects others.
public enum ProviderLoadState<Value: Equatable>: Equatable {
    case loading
    case loaded(Value, updatedAt: Date)
    case needsPermission(Permission)
    case needsToken(ConnectedService)
    case failed(String)

    public var value: Value? {
        if case .loaded(let v, _) = self { return v }
        return nil
    }

    public var updatedAt: Date? {
        if case .loaded(_, let date) = self { return date }
        return nil
    }

    public var errorMessage: String? {
        if case .failed(let msg) = self { return msg }
        return nil
    }
}
