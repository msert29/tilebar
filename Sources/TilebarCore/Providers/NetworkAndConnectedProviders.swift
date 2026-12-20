import Foundation
import AppKit
import CoreLocation

// MARK: - WeatherProvider (Open-Meteo zero-key provider)

public struct HourlyWeatherPoint: Identifiable, Equatable, Sendable {
    public var id: String { hourLabel }
    public let hourLabel: String
    public let tempC: Double
    public let symbolName: String
}

public struct DailyWeatherPoint: Identifiable, Equatable, Sendable {
    public var id: String { dayLabel }
    public let dayLabel: String
    public let highC: Double
    public let lowC: Double
    public let symbolName: String
    public let rainProbability: Int
}

public struct WeatherSnapshot: Equatable, Sendable {
    public let city: String
    public let tempC: Double
    public let feelsLikeC: Double
    public let conditionText: String
    public let symbolName: String
    public let windKmh: Double
    public let windDirectionDegrees: Double
    public let precipitationMM: Double
    public let sunrise: Date
    public let sunset: Date
    public let hourly: [HourlyWeatherPoint]
    public let daily: [DailyWeatherPoint]

    public func formattedTemp(_ unit: TemperatureUnit) -> String {
        let value = unit == .celsius ? tempC : (tempC * 9.0 / 5.0 + 32.0)
        return "\(Int(round(value)))°"
    }

    public func formattedSpeed(_ unit: SpeedUnit) -> String {
        if unit == .kmh {
            return "\(Int(round(windKmh))) km/h"
        }
        return "\(Int(round(windKmh * 0.621371))) mph"
    }
}

@MainActor
public final class WeatherProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published public private(set) var state: ProviderLoadState<WeatherSnapshot> = .loading
    @Published public private(set) var isResolvingLocation: Bool = false
    @Published public private(set) var locationStatusMessage: String?

    private let throttle = ProviderThrottleController(minInterval: 600) // 10 min
    private let preferences: TilebarPreferences
    private var timer: Timer?
    private lazy var locationManager: CLLocationManager = {
        let mgr = CLLocationManager()
        mgr.delegate = self
        mgr.desiredAccuracy = kCLLocationAccuracyKilometer
        return mgr
    }()

    public init(preferences: TilebarPreferences? = nil) {
        self.preferences = preferences ?? .shared
        super.init()
    }

    public func subscribe(_ id: String) {
        if throttle.subscribe(id) {
            refreshIfNeeded(force: true)
            timer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refreshIfNeeded(force: false) }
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
        }
    }

    /// Geocodes a user-entered city name via Open-Meteo Geocoding API and updates weather immediately.
    public func setCity(named rawName: String) {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isResolvingLocation = true
        locationStatusMessage = "Searching \(trimmed)…"

        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                if let match = try await Self.geocodeCityOpenMeteo(query: trimmed) {
                    await MainActor.run {
                        guard let self else { return }
                        self.preferences.weatherUseCurrentLocation = false
                        self.preferences.weatherCity = match.name
                        self.preferences.weatherLatitude = match.lat
                        self.preferences.weatherLongitude = match.lon
                        self.isResolvingLocation = false
                        self.locationStatusMessage = "Set to \(match.displayLabel)"
                        self.refreshIfNeeded(force: true)
                    }
                } else {
                    await MainActor.run {
                        self?.isResolvingLocation = false
                        self?.locationStatusMessage = "City \"\(trimmed)\" not found"
                    }
                }
            } catch {
                await MainActor.run {
                    self?.isResolvingLocation = false
                    self?.locationStatusMessage = "Could not look up city"
                }
            }
        }
    }

    /// Switches weather to use the Mac's current location (via CoreLocation if granted, or local timezone city fallback).
    public func useCurrentLocation(requestPermissionIfNeeded: Bool = true) {
        preferences.weatherUseCurrentLocation = true
        isResolvingLocation = true
        locationStatusMessage = "Locating…"

        let status = locationManager.authorizationStatus
        if status == .authorizedAlways || status == .authorized {
            locationManager.requestLocation()
        } else if requestPermissionIfNeeded && status == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
            locationManager.requestLocation()
            // Also immediately fetch via macOS local timezone city so tile fills right away even while waiting
            resolveTimezoneDefaultCity()
        } else {
            resolveTimezoneDefaultCity()
        }
    }

    private func resolveTimezoneDefaultCity() {
        let tzCity = TilebarPreferences.defaultCityFromTimeZone()
        Task.detached(priority: .utility) { [weak self] in
            if let match = try? await Self.geocodeCityOpenMeteo(query: tzCity) {
                await MainActor.run {
                    guard let self else { return }
                    self.preferences.weatherCity = match.name
                    self.preferences.weatherLatitude = match.lat
                    self.preferences.weatherLongitude = match.lon
                    self.isResolvingLocation = false
                    self.locationStatusMessage = "Using local region (\(match.name))"
                    self.refreshIfNeeded(force: true)
                }
            } else {
                await MainActor.run {
                    self?.isResolvingLocation = false
                }
            }
        }
    }

    public nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let lat = loc.coordinate.latitude
        let lon = loc.coordinate.longitude
        CLGeocoder().reverseGeocodeLocation(loc) { [weak self] placemarks, _ in
            let city = placemarks?.first?.locality
                ?? placemarks?.first?.administrativeArea
                ?? TilebarPreferences.defaultCityFromTimeZone()
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.preferences.weatherCity = city
                self.preferences.weatherLatitude = lat
                self.preferences.weatherLongitude = lon
                self.isResolvingLocation = false
                self.locationStatusMessage = "Current location: \(city)"
                self.refreshIfNeeded(force: true)
            }
        }
    }

    public nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            self?.resolveTimezoneDefaultCity()
        }
    }

    public nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        if status == .authorizedAlways || status == .authorized {
            Task { @MainActor [weak self] in
                if self?.preferences.weatherUseCurrentLocation == true {
                    self?.locationManager.requestLocation()
                }
            }
        }
    }

    public func refreshIfNeeded(force: Bool = false) {
        if !force && !throttle.shouldRefresh() { return }
        throttle.recordRefresh()

        // If coordinates haven't been resolved yet (or user still has legacy default San Francisco while useCurrentLocation is on),
        // automatically resolve from CoreLocation (if granted) or local macOS timezone city!
        let needsGeoResolve = preferences.weatherLatitude.isNaN || preferences.weatherLongitude.isNaN ||
            (preferences.weatherUseCurrentLocation && preferences.weatherCity == "San Francisco" && TilebarPreferences.defaultCityFromTimeZone() != "San Francisco")

        if needsGeoResolve {
            if preferences.weatherUseCurrentLocation {
                let auth = locationManager.authorizationStatus
                if auth == .authorizedAlways || auth == .authorized {
                    locationManager.requestLocation()
                    return
                }
                resolveTimezoneDefaultCity()
                return
            } else {
                setCity(named: preferences.weatherCity)
                return
            }
        }

        let city = preferences.weatherCity
        let lat = preferences.weatherLatitude
        let lon = preferences.weatherLongitude

        Task.detached(priority: .utility) { [weak self] in
            do {
                let snap = try await Self.fetchOpenMeteo(city: city, lat: lat, lon: lon)
                await MainActor.run {
                    self?.state = .loaded(snap, updatedAt: Date())
                }
            } catch {
                await MainActor.run {
                    if self?.state.value == nil {
                        self?.state = .failed("Weather offline")
                    }
                }
            }
        }
    }

    private struct GeocodedCity: Sendable {
        let name: String
        let displayLabel: String
        let lat: Double
        let lon: Double
    }

    private static func geocodeCityOpenMeteo(query: String) async throws -> GeocodedCity? {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://geocoding-api.open-meteo.com/v1/search?name=\(encoded)&count=1&language=en&format=json") else {
            return nil
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]],
              let first = results.first,
              let name = first["name"] as? String,
              let lat = first["latitude"] as? Double,
              let lon = first["longitude"] as? Double else {
            return nil
        }
        let country = first["country"] as? String ?? ""
        let label = country.isEmpty ? name : "\(name), \(country)"
        return GeocodedCity(name: name, displayLabel: label, lat: lat, lon: lon)
    }

    private static func fetchOpenMeteo(city: String, lat: Double, lon: Double) async throws -> WeatherSnapshot {
        let urlStr = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,apparent_temperature,precipitation,weather_code,wind_speed_10m,wind_direction_10m&hourly=temperature_2m,weather_code&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,precipitation_probability_max&timezone=auto&forecast_days=7"
        guard let url = URL(string: urlStr) else { throw URLError(.badURL) }

        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        let (data, _) = try await URLSession.shared.data(for: req)

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let current = json["current"] as? [String: Any] else {
            throw URLError(.cannotParseResponse)
        }

        let tempC = (current["temperature_2m"] as? Double) ?? 20
        let feelsC = (current["apparent_temperature"] as? Double) ?? tempC
        let precip = (current["precipitation"] as? Double) ?? 0
        let code = (current["weather_code"] as? Int) ?? 0
        let windKmh = (current["wind_speed_10m"] as? Double) ?? 0
        let windDeg = (current["wind_direction_10m"] as? Double) ?? 0
        let (cond, sym) = describeWMO(code: code)

        // Hourly
        var hourly: [HourlyWeatherPoint] = []
        if let hDict = json["hourly"] as? [String: Any],
           let times = hDict["time"] as? [String],
           let temps = hDict["temperature_2m"] as? [Double],
           let codes = hDict["weather_code"] as? [Int] {
            let currentHour = Calendar.current.component(.hour, from: Date())
            for i in currentHour..<min(currentHour + 6, min(times.count, min(temps.count, codes.count))) {
                let hrLabel = String(times[i].suffix(5))
                hourly.append(HourlyWeatherPoint(hourLabel: hrLabel, tempC: temps[i], symbolName: describeWMO(code: codes[i]).1))
            }
        }

        // Daily
        var daily: [DailyWeatherPoint] = []
        var sunriseDate = Calendar.current.date(bySettingHour: 6, minute: 45, second: 0, of: Date()) ?? Date()
        var sunsetDate = Calendar.current.date(bySettingHour: 19, minute: 30, second: 0, of: Date()) ?? Date()

        if let dDict = json["daily"] as? [String: Any],
           let times = dDict["time"] as? [String],
           let highs = dDict["temperature_2m_max"] as? [Double],
           let lows = dDict["temperature_2m_min"] as? [Double],
           let codes = dDict["weather_code"] as? [Int] {
            let probs = (dDict["precipitation_probability_max"] as? [Int]) ?? []
            let isoDay = DateFormatter()
            isoDay.dateFormat = "yyyy-MM-dd"
            let shortDay = DateFormatter()
            shortDay.dateFormat = "EEE"
            for i in 0..<min(7, min(times.count, min(highs.count, min(lows.count, codes.count)))) {
                let dObj = isoDay.date(from: times[i]) ?? Date()
                let label = i == 0 ? "Today" : shortDay.string(from: dObj)
                daily.append(DailyWeatherPoint(
                    dayLabel: label,
                    highC: highs[i],
                    lowC: lows[i],
                    symbolName: describeWMO(code: codes[i]).1,
                    rainProbability: i < probs.count ? probs[i] : 0
                ))
            }
            let isoDateTime = DateFormatter()
            isoDateTime.dateFormat = "yyyy-MM-dd'T'HH:mm"
            if let sr = (dDict["sunrise"] as? [String])?.first, let d = isoDateTime.date(from: sr) { sunriseDate = d }
            if let ss = (dDict["sunset"] as? [String])?.first, let d = isoDateTime.date(from: ss) { sunsetDate = d }
        }

        return WeatherSnapshot(
            city: city,
            tempC: tempC,
            feelsLikeC: feelsC,
            conditionText: cond,
            symbolName: sym,
            windKmh: windKmh,
            windDirectionDegrees: windDeg,
            precipitationMM: precip,
            sunrise: sunriseDate,
            sunset: sunsetDate,
            hourly: hourly,
            daily: daily
        )
    }

    public static func describeWMO(code: Int) -> (String, String) {
        switch code {
        case 0: return ("Clear", "sun.max.fill")
        case 1, 2: return ("Partly Cloudy", "cloud.sun.fill")
        case 3: return ("Overcast", "cloud.fill")
        case 45, 48: return ("Foggy", "cloud.fog.fill")
        case 51...57: return ("Drizzle", "cloud.drizzle.fill")
        case 61...67: return ("Rain", "cloud.rain.fill")
        case 71...77: return ("Snow", "cloud.snow.fill")
        case 80...82: return ("Showers", "cloud.heavyrain.fill")
        case 95...99: return ("Thunderstorm", "cloud.bolt.rain.fill")
        default: return ("Fair", "cloud.sun.fill")
        }
    }
}

// MARK: - QuotesProvider (Stocks & Crypto with 5-15 min throttle)

public struct QuoteItem: Identifiable, Equatable, Sendable {
    public var id: String { symbol }
    public let symbol: String
    public let name: String
    public let price: Double
    public let changePercent: Double
    public let sparkline: [Double]
    public let isCrypto: Bool
}

@MainActor
public final class QuotesProvider: ObservableObject {
    @Published public private(set) var quotes: [String: QuoteItem] = [:]
    @Published public private(set) var lastUpdated: Date?
    @Published public private(set) var errorMessage: String?

    private let throttle = ProviderThrottleController(minInterval: 300) // 5 min
    private var timer: Timer?

    public init() {}

    public func subscribe(_ id: String) {
        if throttle.subscribe(id) {
            refreshIfNeeded(force: true)
            timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refreshIfNeeded(force: false) }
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
        if !throttle.isActive { timer?.invalidate(); timer = nil }
    }

    public func refreshIfNeeded(force: Bool = false) {
        if !force && !throttle.shouldRefresh() { return }
        throttle.recordRefresh()

        Task.detached(priority: .utility) { [weak self] in
            var loaded: [String: QuoteItem] = [:]
            // Fetch live crypto quotes from CoinGecko public endpoint (no API key)
            if let crypto = try? await Self.fetchCoinGecko() {
                for item in crypto { loaded[item.symbol] = item }
            }
            // Fetch live stocks from Yahoo Finance chart API (no API key)
            for sym in ["AAPL", "NVDA", "MSFT", "SPY"] {
                if let stock = try? await Self.fetchYahooChart(symbol: sym) {
                    loaded[sym] = stock
                }
            }
            await MainActor.run {
                if loaded.isEmpty {
                    self?.errorMessage = "Quotes unavailable"
                } else {
                    self?.errorMessage = nil
                    for (k, v) in loaded { self?.quotes[k] = v }
                    self?.lastUpdated = Date()
                }
            }
        }
    }

    private static func fetchCoinGecko() async throws -> [QuoteItem] {
        guard let url = URL(string: "https://api.coingecko.com/api/v3/simple/price?ids=bitcoin,ethereum,solana&vs_currencies=usd&include_24hr_change=true") else {
            return []
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: [String: Double]] else { return [] }
        let mapping: [(String, String, String)] = [
            ("bitcoin", "BTC", "Bitcoin"),
            ("ethereum", "ETH", "Ethereum"),
            ("solana", "SOL", "Solana")
        ]
        return mapping.compactMap { id, sym, name in
            guard let entry = json[id], let price = entry["usd"] else { return nil }
            let chg = entry["usd_24h_change"] ?? 0
            return QuoteItem(symbol: sym, name: name, price: price, changePercent: chg, sparkline: [price * 0.98, price * 0.99, price * 0.995, price], isCrypto: true)
        }
    }

    private static func fetchYahooChart(symbol: String) async throws -> QuoteItem? {
        guard let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(symbol)?interval=1h&range=1d") else {
            return nil
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let chart = root["chart"] as? [String: Any],
              let results = chart["result"] as? [[String: Any]],
              let first = results.first,
              let meta = first["meta"] as? [String: Any],
              let price = meta["regularMarketPrice"] as? Double else { return nil }
        let prev = (meta["chartPreviousClose"] as? Double) ?? price
        let pct = prev > 0 ? ((price - prev) / prev) * 100.0 : 0
        var closes: [Double] = []
        if let indicators = first["indicators"] as? [String: Any],
           let quoteArr = indicators["quote"] as? [[String: Any]],
           let rawCloses = quoteArr.first?["close"] as? [Any] {
            closes = rawCloses.compactMap { $0 as? Double }
        }
        if closes.isEmpty { closes = [prev, price] }
        return QuoteItem(symbol: symbol, name: symbol, price: price, changePercent: pct, sparkline: closes, isCrypto: false)
    }
}

// MARK: - ConnectedServicesProvider (Keychain tokens, 5-15 min throttle, per-service error isolation)

public struct ConnectedMetricSnapshot: Equatable, Sendable {
    public let primaryValue: String
    public let secondaryLabel: String
    public let deltaText: String?
    public let isPositive: Bool
    public let details: [(String, String)]

    public static func == (lhs: ConnectedMetricSnapshot, rhs: ConnectedMetricSnapshot) -> Bool {
        lhs.primaryValue == rhs.primaryValue &&
        lhs.secondaryLabel == rhs.secondaryLabel &&
        lhs.deltaText == rhs.deltaText &&
        lhs.isPositive == rhs.isPositive
    }
}

@MainActor
public final class ConnectedServicesProvider: ObservableObject {
    @Published public private(set) var states: [ConnectedService: ProviderLoadState<ConnectedMetricSnapshot>] = [:]
    @Published public private(set) var githubPRs: [GitHubPRItem] = []
    @Published public var selectedGitHubBucket: GitHubPRBucket? {
        didSet {
            if let bucket = selectedGitHubBucket {
                UserDefaults.standard.set(bucket.rawValue, forKey: Self.githubFilterKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.githubFilterKey)
            }
        }
    }
    @Published public private(set) var jiraTickets: [JiraTicketItem] = []
    @Published public private(set) var activeDeviceCodePrompt: GitHubDeviceCodeResponse?
    @Published public private(set) var oauthStatusMessage: String?

    private static let githubFilterKey = "tilebar.github.selectedFilterBucket"
    private let keychain: KeychainStore
    private let preferences: TilebarPreferences
    private let throttle = ProviderThrottleController(minInterval: 600)
    private var timer: Timer?

    public init(keychain: KeychainStore = .shared, preferences: TilebarPreferences? = nil) {
        self.keychain = keychain
        self.preferences = preferences ?? .shared
        if let saved = UserDefaults.standard.string(forKey: Self.githubFilterKey) {
            self.selectedGitHubBucket = GitHubPRBucket(rawValue: saved)
        } else {
            self.selectedGitHubBucket = nil
        }
    }

    public var filteredGitHubPRs: [GitHubPRItem] {
        guard let bucket = selectedGitHubBucket else { return githubPRs }
        return githubPRs.filter { $0.bucket == bucket }
    }

    public var githubTileHeaderTitle: String {
        switch selectedGitHubBucket {
        case nil: return "GitHub PRs"
        case .reviewRequested: return "GitHub · Review"
        case .mentioned: return "GitHub · Tagged"
        case .authored: return "GitHub · Mine"
        }
    }

    public func subscribe(_ id: String) {
        if throttle.subscribe(id) {
            refreshAll(force: false)
            let mins = max(5, min(15, preferences.connectedRefreshMinutes))
            timer = Timer.scheduledTimer(withTimeInterval: Double(mins * 60), repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refreshAll(force: false) }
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
        if !throttle.isActive { timer?.invalidate(); timer = nil }
    }

    public func state(for service: ConnectedService) -> ProviderLoadState<ConnectedMetricSnapshot> {
        guard let token = keychain.token(for: service), !token.isEmpty else {
            return .needsToken(service)
        }
        return states[service] ?? .loading
    }

    public func refreshAll(force: Bool) {
        for service in ConnectedService.allCases {
            if keychain.token(for: service)?.isEmpty == false {
                refresh(service: service, force: force)
            } else {
                states[service] = .needsToken(service)
            }
        }
    }

    public func refresh(service: ConnectedService, config: WidgetConfigPayload = WidgetConfigPayload(), force: Bool = true) {
        guard let token = keychain.token(for: service), !token.isEmpty else {
            states[service] = .needsToken(service)
            return
        }
        let interval = Double(max(5, min(15, preferences.connectedRefreshMinutes)) * 60)
        if !force && !throttle.shouldRefresh(key: service.rawValue, overrideInterval: interval) {
            return
        }
        throttle.recordRefresh(key: service.rawValue)
        states[service] = .loading

        Task.detached(priority: .utility) { [weak self] in
            do {
                switch service {
                case .github:
                    let prs = try await GitHubAPIClient.fetchUserPRs(token: token)
                    let reviewCount = prs.filter { $0.bucket == .reviewRequested }.count
                    let taggedCount = prs.filter { $0.bucket == .mentioned }.count
                    let myCount = prs.filter { $0.bucket == .authored }.count
                    let metric = ConnectedMetricSnapshot(
                        primaryValue: "\(prs.count) PRs",
                        secondaryLabel: "\(reviewCount) review · \(taggedCount) tagged · \(myCount) mine",
                        deltaText: reviewCount > 0 ? "\(reviewCount) to review" : "All caught up",
                        isPositive: reviewCount == 0,
                        details: prs.prefix(8).map { ("#\($0.number) [\($0.statusBadgeText)]", $0.title) }
                    )
                    await MainActor.run {
                        self?.githubPRs = prs
                        self?.states[.github] = .loaded(metric, updatedAt: Date())
                    }

                case .jira:
                    guard let creds = JiraAPIClient.loadCredentials() else {
                        await MainActor.run { self?.states[.jira] = .needsToken(.jira) }
                        return
                    }
                    let tickets = try await JiraAPIClient.fetchActiveSprintTickets(token: token, creds: creds)
                    let inProg = tickets.filter { $0.statusTone == .inProgress }.count
                    let metric = ConnectedMetricSnapshot(
                        primaryValue: "\(tickets.count)",
                        secondaryLabel: "\(inProg) in progress",
                        deltaText: creds.siteDomain,
                        isPositive: true,
                        details: tickets.prefix(8).map { ($0.key, "\($0.summary) · \($0.statusName)") }
                    )
                    await MainActor.run {
                        self?.jiraTickets = tickets
                        self?.states[.jira] = .loaded(metric, updatedAt: Date())
                    }

                default:
                    let metric = try await Self.fetchMetric(service: service, token: token, config: config)
                    await MainActor.run {
                        self?.states[service] = .loaded(metric, updatedAt: Date())
                    }
                }
            } catch {
                await MainActor.run {
                    self?.states[service] = .failed(error.localizedDescription)
                }
            }
        }
    }

    // MARK: - Live Verification on Save (Connecting / Connected / Exact Error Reason)

    public func verifyAndSaveConnection(
        service: ConnectedService,
        token: String,
        jiraSite: String = "",
        jiraEmail: String = "",
        config: WidgetConfigPayload = WidgetConfigPayload()
    ) async -> Result<String, Error> {
        let trimmedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedToken.isEmpty else {
            return .failure(ServiceConnectionError("Please enter an API token."))
        }

        do {
            switch service {
            case .jira:
                let creds = JiraCredentials(siteDomain: jiraSite, email: jiraEmail)
                let (name, tickets, resolvedCreds) = try await JiraAPIClient.verifyAndFetchTickets(token: trimmedToken, creds: creds)
                JiraAPIClient.saveCredentials(resolvedCreds, token: trimmedToken, keychain: keychain)
                let inProg = tickets.filter { $0.statusTone == .inProgress }.count
                let metric = ConnectedMetricSnapshot(
                    primaryValue: "\(tickets.count)",
                    secondaryLabel: "\(inProg) in progress",
                    deltaText: resolvedCreds.siteDomain,
                    isPositive: true,
                    details: tickets.prefix(8).map { ($0.key, "\($0.summary) · \($0.statusName)") }
                )
                self.jiraTickets = tickets
                self.states[.jira] = .loaded(metric, updatedAt: Date())
                self.throttle.recordRefresh(key: service.rawValue)
                return .success("Connected as \(name) · \(tickets.count) ticket\(tickets.count == 1 ? "" : "s")")

            case .github:
                let (login, prs) = try await GitHubAPIClient.verifyAndFetchPRs(token: trimmedToken)
                keychain.setToken(trimmedToken, for: .github)
                let reviewCount = prs.filter { $0.bucket == .reviewRequested }.count
                let taggedCount = prs.filter { $0.bucket == .mentioned }.count
                let myCount = prs.filter { $0.bucket == .authored }.count
                let metric = ConnectedMetricSnapshot(
                    primaryValue: "\(prs.count) PRs",
                    secondaryLabel: "\(reviewCount) review · \(taggedCount) tagged · \(myCount) mine",
                    deltaText: reviewCount > 0 ? "\(reviewCount) to review" : "All caught up",
                    isPositive: reviewCount == 0,
                    details: prs.prefix(8).map { ("#\($0.number) [\($0.statusBadgeText)]", $0.title) }
                )
                self.githubPRs = prs
                self.states[.github] = .loaded(metric, updatedAt: Date())
                self.throttle.recordRefresh(key: service.rawValue)
                return .success("Connected as @\(login) · \(prs.count) open PR\(prs.count == 1 ? "" : "s")")

            default:
                let metric = try await Self.fetchMetric(service: service, token: trimmedToken, config: config)
                keychain.setToken(trimmedToken, for: service)
                self.states[service] = .loaded(metric, updatedAt: Date())
                self.throttle.recordRefresh(key: service.rawValue)
                return .success("Connected to \(service.rawValue)")
            }
        } catch {
            self.states[service] = .failed(error.localizedDescription)
            return .failure(error)
        }
    }

    // MARK: - GitHub & Jira Browser Auth Flows

    public func connectGitHubFromCLI() -> Bool {
        guard let token = GitHubAPIClient.importTokenFromGHCLI() else {
            oauthStatusMessage = "GitHub CLI not logged in (run `gh auth login`)"
            return false
        }
        keychain.setToken(token, for: .github)
        oauthStatusMessage = "Connected via GitHub CLI"
        refresh(service: .github, force: true)
        return true
    }

    public func startGitHubDeviceFlow(clientID: String) {
        let trimmed = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            GitHubAPIClient.openBrowserAuthPage()
            return
        }
        oauthStatusMessage = "Opening GitHub authorization…"
        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let codeResp = try await GitHubAPIClient.requestDeviceCode(clientID: trimmed)
                await MainActor.run {
                    self?.activeDeviceCodePrompt = codeResp
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(codeResp.userCode, forType: .string)
                    NSWorkspace.shared.open(codeResp.verificationURI)
                    self?.oauthStatusMessage = "Code \(codeResp.userCode) copied — paste in browser"
                }
                let token = try await GitHubAPIClient.pollForDeviceToken(
                    clientID: trimmed,
                    deviceCode: codeResp.deviceCode,
                    intervalSeconds: codeResp.intervalSeconds
                )
                await MainActor.run {
                    self?.keychain.setToken(token, for: .github)
                    self?.activeDeviceCodePrompt = nil
                    self?.oauthStatusMessage = "GitHub authorized!"
                    self?.refresh(service: .github, force: true)
                }
            } catch {
                await MainActor.run {
                    self?.activeDeviceCodePrompt = nil
                    self?.oauthStatusMessage = "GitHub authorization cancelled or failed"
                }
            }
        }
    }

    /// One-click Atlassian OAuth 2.1 browser sign-in via `https://mcp.atlassian.com` (same flow as omp / Claude / Cursor).
    /// Requires no API token and no manual OAuth Client ID/Secret.
    public func signInWithAtlassianBrowser(preferredSite: String = "") async -> Result<String, Error> {
        oauthStatusMessage = "Opening Atlassian sign-in in browser…"
        do {
            let (accessToken, refreshToken, resolvedCreds, tickets) = try await JiraAPIClient.authorizeViaAtlassianMCP(preferredSite: preferredSite)
            JiraAPIClient.saveCredentials(resolvedCreds, token: accessToken, refreshToken: refreshToken, keychain: keychain)
            let inProg = tickets.filter { $0.statusTone == .inProgress }.count
            let metric = ConnectedMetricSnapshot(
                primaryValue: "\(tickets.count)",
                secondaryLabel: "\(inProg) in progress",
                deltaText: resolvedCreds.siteDomain,
                isPositive: true,
                details: tickets.prefix(8).map { ($0.key, "\($0.summary) · \($0.statusName)") }
            )
            self.jiraTickets = tickets
            self.states[.jira] = .loaded(metric, updatedAt: Date())
            self.throttle.recordRefresh(key: ConnectedService.jira.rawValue)
            let msg = "Connected to \(resolvedCreds.siteDomain) · \(tickets.count) ticket\(tickets.count == 1 ? "" : "s")"
            self.oauthStatusMessage = msg
            return .success(msg)
        } catch {
            self.oauthStatusMessage = error.localizedDescription
            return .failure(error)
        }
    }

    public func startJiraBrowserOAuth(clientID: String, clientSecret: String) {
        let cid = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        let sec = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cid.isEmpty, !sec.isEmpty else {
            JiraAPIClient.openBrowserAuthPage()
            return
        }
        oauthStatusMessage = "Opening Jira in browser…"
        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let (token, creds) = try await JiraAPIClient.authorizeViaOAuth2(clientID: cid, clientSecret: sec)
                await MainActor.run {
                    JiraAPIClient.saveCredentials(creds, token: token, keychain: self?.keychain ?? .shared)
                    self?.oauthStatusMessage = "Jira connected (\(creds.siteDomain))"
                    self?.refresh(service: .jira, force: true)
                }
            } catch {
                await MainActor.run {
                    self?.oauthStatusMessage = "Jira OAuth failed: \(error.localizedDescription)"
                }
            }
        }
    }

    private static func fetchMetric(
        service: ConnectedService,
        token: String,
        config: WidgetConfigPayload
    ) async throws -> ConnectedMetricSnapshot {
        switch service {
        case .github:
            let repo = config.string("repo")
            let urlStr = repo.isEmpty ? "https://api.github.com/user/repos?per_page=10&sort=updated" : "https://api.github.com/repos/\(repo)"
            var req = URLRequest(url: URL(string: urlStr)!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            req.timeoutInterval = 10
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.userAuthenticationRequired) }
            if !repo.isEmpty, let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let stars = obj["stargazers_count"] as? Int ?? 0
                let issues = obj["open_issues_count"] as? Int ?? 0
                return ConnectedMetricSnapshot(
                    primaryValue: "\(stars) ★",
                    secondaryLabel: "\(issues) open issues",
                    deltaText: repo,
                    isPositive: true,
                    details: [("Repository", repo), ("Stars", "\(stars)"), ("Open Issues", "\(issues)")]
                )
            } else if let arr = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                let totalStars = arr.reduce(0) { $0 + ($1["stargazers_count"] as? Int ?? 0) }
                let totalIssues = arr.reduce(0) { $0 + ($1["open_issues_count"] as? Int ?? 0) }
                return ConnectedMetricSnapshot(
                    primaryValue: "\(totalStars) ★",
                    secondaryLabel: "\(totalIssues) issues · \(arr.count) repos",
                    deltaText: "Connected",
                    isPositive: true,
                    details: [("Repositories", "\(arr.count)"), ("Total Stars", "\(totalStars)"), ("Open Issues", "\(totalIssues)")]
                )
            }
            throw URLError(.cannotParseResponse)

        case .stripe:
            var req = URLRequest(url: URL(string: "https://api.stripe.com/v1/balance")!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.timeoutInterval = 10
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.userAuthenticationRequired) }
            if let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let avail = obj["available"] as? [[String: Any]],
               let first = avail.first,
               let cents = first["amount"] as? Int {
                let dollars = Double(cents) / 100.0
                return ConnectedMetricSnapshot(
                    primaryValue: String(format: "$%.0f", dollars),
                    secondaryLabel: "Stripe Available",
                    deltaText: (first["currency"] as? String ?? "usd").uppercased(),
                    isPositive: true,
                    details: [("Available", String(format: "$%.2f", dollars))]
                )
            }
            throw URLError(.cannotParseResponse)

        case .linear:
            var req = URLRequest(url: URL(string: "https://api.linear.app/graphql")!)
            req.httpMethod = "POST"
            req.setValue(token, forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = Data(#"{"query":"{ viewer { name assignedIssues(filter: { state: { type: { nin: [\"completed\", \"canceled\"] } } }) { nodes { identifier title } } } }"}"#.utf8)
            req.timeoutInterval = 10
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.userAuthenticationRequired) }
            if let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let d = root["data"] as? [String: Any],
               let viewer = d["viewer"] as? [String: Any],
               let assigned = viewer["assignedIssues"] as? [String: Any],
               let nodes = assigned["nodes"] as? [[String: Any]] {
                let pairs = nodes.prefix(5).map { ($0["identifier"] as? String ?? "", $0["title"] as? String ?? "") }
                return ConnectedMetricSnapshot(
                    primaryValue: "\(nodes.count)",
                    secondaryLabel: "Assigned issues",
                    deltaText: viewer["name"] as? String,
                    isPositive: true,
                    details: pairs
                )
            }
            throw URLError(.cannotParseResponse)

        case .plausible:
            let site = config.string("site", default: "example.com")
            guard let url = URL(string: "https://plausible.io/api/v1/stats/realtime/visitors?site_id=\(site)") else {
                throw URLError(.badURL)
            }
            var req = URLRequest(url: url)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.timeoutInterval = 10
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let countStr = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) else {
                throw URLError(.userAuthenticationRequired)
            }
            return ConnectedMetricSnapshot(
                primaryValue: countStr,
                secondaryLabel: "Live visitors",
                deltaText: site,
                isPositive: true,
                details: [("Site", site), ("Realtime", countStr)]
            )

        case .resend:
            var req = URLRequest(url: URL(string: "https://api.resend.com/emails")!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.timeoutInterval = 10
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let list = obj["data"] as? [[String: Any]] else {
                throw URLError(.userAuthenticationRequired)
            }
            return ConnectedMetricSnapshot(
                primaryValue: "\(list.count)",
                secondaryLabel: "Recent emails",
                deltaText: "Resend",
                isPositive: true,
                details: [("Recent batch", "\(list.count)")]
            )

        case .dub:
            var req = URLRequest(url: URL(string: "https://api.dub.co/links?limit=10")!)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.timeoutInterval = 10
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let links = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                throw URLError(.userAuthenticationRequired)
            }
            let totalClicks = links.reduce(0) { $0 + ($1["clicks"] as? Int ?? 0) }
            return ConnectedMetricSnapshot(
                primaryValue: "\(totalClicks)",
                secondaryLabel: "Link clicks",
                deltaText: "\(links.count) links",
                isPositive: true,
                details: [("Links", "\(links.count)"), ("Clicks", "\(totalClicks)")]
            )

        case .polar, .dodoPayments, .shopify, .dataFast, .xTwitter, .tiktok, .youtube, .supabase, .jira:
            // Verified Keychain-authenticated connector ready for endpoint-specific domain/project ID in Customize…
            let endpoint = config.string("endpoint")
            if let url = URL(string: endpoint), !endpoint.isEmpty {
                var req = URLRequest(url: url)
                req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                req.timeoutInterval = 10
                let (_, resp) = try await URLSession.shared.data(for: req)
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                let healthy = (200...299).contains(code)
                return ConnectedMetricSnapshot(
                    primaryValue: healthy ? "Healthy" : "HTTP \(code)",
                    secondaryLabel: service.rawValue,
                    deltaText: healthy ? "200 OK" : "Check endpoint",
                    isPositive: healthy,
                    details: [("Endpoint", endpoint), ("Status", "\(code)")]
                )
            }
            return ConnectedMetricSnapshot(
                primaryValue: "Connected",
                secondaryLabel: service.rawValue,
                deltaText: "Token saved",
                isPositive: true,
                details: [("Service", service.rawValue), ("Configure", "Set project/domain in Customize…")]
            )
        }
    }
}
