import Foundation
import AppKit
import Network
import CryptoKit

// MARK: - GitHub PR Models & Client

public enum GitHubPRBucket: String, Codable, CaseIterable, Hashable, Sendable {
    case reviewRequested = "Review"
    case mentioned = "Tagged"
    case authored = "Open"

    public var tabTitle: String {
        switch self {
        case .reviewRequested: return "To Review"
        case .mentioned: return "Tagged"
        case .authored: return "My PRs"
        }
    }
}

public struct GitHubPRItem: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let number: Int
    public let title: String
    public let repoName: String
    public let url: URL?
    public let bucket: GitHubPRBucket
    public let isDraft: Bool

    public var statusBadgeText: String {
        if isDraft && bucket == .authored { return "Draft" }
        return bucket.rawValue
    }
}

public struct GitHubDeviceCodeResponse: Sendable {
    public let deviceCode: String
    public let userCode: String
    public let verificationURI: URL
    public let intervalSeconds: Int
    public let expiresInSeconds: Int
}

public struct ServiceConnectionError: LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

public enum GitHubAPIClient {
    public static let browserTokenURL = URL(string: "https://github.com/settings/tokens/new?description=Tilebar&scopes=repo,read:user")!

    public static func openBrowserAuthPage() {
        NSWorkspace.shared.open(browserTokenURL)
    }

    public static func isGHCLIInstalled() -> Bool {
        ghBinaryPath() != nil
    }

    public static func ghBinaryPath() -> String? {
        for path in ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/usr/bin/gh"] {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return nil
    }

    /// Reads an already-authenticated GitHub CLI token (`gh auth token`) if available.
    public static func importTokenFromGHCLI() -> String? {
        guard let path = ghBinaryPath() else { return nil }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = ["auth", "token"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let token = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (token?.isEmpty == false) ? token : nil
        } catch {
            return nil
        }
    }

    /// Verifies GitHub token via `/user` and fetches PRs, returning username + PRs or an exact failure reason.
    public static func verifyAndFetchPRs(token: String) async throws -> (username: String, prs: [GitHubPRItem]) {
        var userReq = URLRequest(url: URL(string: "https://api.github.com/user")!)
        userReq.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        userReq.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        userReq.timeoutInterval = 10
        let (uData, uResp) = try await URLSession.shared.data(for: userReq)
        let code = (uResp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 {
            throw ServiceConnectionError("Invalid or expired GitHub token (HTTP 401).")
        }
        if code == 403 {
            let msg = (try? JSONSerialization.jsonObject(with: uData) as? [String: Any])?["message"] as? String
            throw ServiceConnectionError("GitHub access forbidden (HTTP 403): \(msg ?? "check token scopes (repo, read:user)").")
        }
        guard (200...299).contains(code) else {
            throw ServiceConnectionError("GitHub returned HTTP \(code).")
        }
        let login = ((try? JSONSerialization.jsonObject(with: uData) as? [String: Any])?["login"] as? String) ?? "GitHub user"
        let prs = try await fetchUserPRs(token: token)
        return (login, prs)
    }

    /// Fetches PRs needing review, PRs authored by the user, and PRs where the user is mentioned/tagged.
    public static func fetchUserPRs(token: String) async throws -> [GitHubPRItem] {
        async let reviewPRs = searchPRs(query: "is:pr is:open review-requested:@me", bucket: .reviewRequested, token: token)
        async let taggedPRs = searchPRs(query: "is:pr is:open mentions:@me", bucket: .mentioned, token: token)
        async let myPRs = searchPRs(query: "is:pr is:open author:@me", bucket: .authored, token: token)

        let (reviews, tagged, mine) = try await (reviewPRs, taggedPRs, myPRs)
        return deduplicatePRs(reviews: reviews, tagged: tagged, mine: mine)
    }

    /// Deduplicates overlapping PRs prioritizing Review Requested > Tagged > My Open PRs.
    public static func deduplicatePRs(
        reviews: [GitHubPRItem],
        tagged: [GitHubPRItem],
        mine: [GitHubPRItem]
    ) -> [GitHubPRItem] {
        var seen = Set<String>()
        var merged: [GitHubPRItem] = []
        for list in [reviews, tagged, mine] {
            for item in list where seen.insert(item.id).inserted {
                merged.append(item)
            }
        }
        return merged
    }

    private static func searchPRs(query: String, bucket: GitHubPRBucket, token: String) async throws -> [GitHubPRItem] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://api.github.com/search/issues?q=\(encoded)&sort=updated&order=desc&per_page=15") else {
            return []
        }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        req.timeoutInterval = 10

        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode == 401 || http.statusCode == 403 {
            throw URLError(.userAuthenticationRequired)
        }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["items"] as? [[String: Any]] else {
            return []
        }

        return items.compactMap { obj in
            guard let number = obj["number"] as? Int,
                  let title = obj["title"] as? String else { return nil }
            let htmlURL = (obj["html_url"] as? String).flatMap(URL.init(string:))
            let repoURL = obj["repository_url"] as? String ?? ""
            let repoParts = repoURL.split(separator: "/").suffix(2).joined(separator: "/")
            let isDraft = (obj["draft"] as? Bool) ?? false
            let key = "\(repoParts)#\(number)"
            return GitHubPRItem(
                id: key,
                number: number,
                title: title,
                repoName: repoParts,
                url: htmlURL,
                bucket: bucket,
                isDraft: isDraft
            )
        }
    }

    // MARK: - GitHub OAuth Device Flow (RFC 8628, zero backend server)

    public static func requestDeviceCode(clientID: String) async throws -> GitHubDeviceCodeResponse {
        var req = URLRequest(url: URL(string: "https://github.com/login/device/code")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = "client_id=\(clientID)&scope=repo%20read:user"
        req.httpBody = Data(body.utf8)

        let (data, _) = try await URLSession.shared.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let deviceCode = json["device_code"] as? String,
              let userCode = json["user_code"] as? String,
              let uriStr = json["verification_uri"] as? String,
              let uri = URL(string: uriStr) else {
            throw URLError(.cannotParseResponse)
        }
        return GitHubDeviceCodeResponse(
            deviceCode: deviceCode,
            userCode: userCode,
            verificationURI: uri,
            intervalSeconds: (json["interval"] as? Int) ?? 5,
            expiresInSeconds: (json["expires_in"] as? Int) ?? 600
        )
    }

    public static func pollForDeviceToken(clientID: String, deviceCode: String, intervalSeconds: Int) async throws -> String {
        let maxAttempts = 60
        var sleepSec = max(5, intervalSeconds)

        for _ in 0..<maxAttempts {
            try await Task.sleep(nanoseconds: UInt64(sleepSec) * 1_000_000_000)

            var req = URLRequest(url: URL(string: "https://github.com/login/oauth/access_token")!)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            let body = "client_id=\(clientID)&device_code=\(deviceCode)&grant_type=urn:ietf:params:oauth:grant-type:device_code"
            req.httpBody = Data(body.utf8)

            let (data, _) = try await URLSession.shared.data(for: req)
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

            if let token = json["access_token"] as? String, !token.isEmpty {
                return token
            }
            if let err = json["error"] as? String {
                if err == "slow_down" {
                    sleepSec += 5
                } else if err == "authorization_pending" {
                    continue
                } else {
                    throw URLError(.userAuthenticationRequired)
                }
            }
        }
        throw URLError(.timedOut)
    }
}

// MARK: - Jira Active Sprint Models & Client

public enum JiraStatusTone: String, Codable, Equatable, Sendable {
    case todo
    case inProgress
    case done

    public static func from(categoryKey: String?, statusName: String) -> JiraStatusTone {
        let lowerName = statusName.lowercased()
        if let key = categoryKey?.lowercased() {
            if key == "done" { return .done }
            if key == "indeterminate" { return .inProgress }
            if key == "new" { return .todo }
        }
        if lowerName.contains("done") || lowerName.contains("closed") || lowerName.contains("resolved") || lowerName.contains("review") {
            return .done
        }
        if lowerName.contains("progress") || lowerName.contains("dev") || lowerName.contains("active") {
            return .inProgress
        }
        return .todo
    }
}

public struct JiraTicketItem: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { key }
    public let key: String          // e.g. "ENG-412"
    public let summary: String      // e.g. "Fix payment webhook retries"
    public let statusName: String   // e.g. "In Progress"
    public let statusTone: JiraStatusTone
    public let url: URL?
}

public struct JiraCredentials: Codable, Equatable, Sendable {
    public var siteDomain: String    // e.g. "company.atlassian.net"
    public var email: String         // used for Basic Auth API token
    public var cloudID: String?      // present when authorized via Atlassian OAuth 2.0 / MCP / Scoped API token
    public var isOAuthBearer: Bool
    public var accountID: String?    // Jira accountId from /myself for fallback JQL
    public var useAtlassianMCP: Bool? // true when signed in via Atlassian's official OAuth 2.1 MCP browser flow
    public var oauthClientID: String? // dynamically registered client_id for refresh_token

    public init(
        siteDomain: String,
        email: String = "",
        cloudID: String? = nil,
        isOAuthBearer: Bool = false,
        accountID: String? = nil,
        useAtlassianMCP: Bool? = nil,
        oauthClientID: String? = nil
    ) {
        let trimmed = siteDomain.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedHost: String
        if let url = URL(string: trimmed.contains("://") ? trimmed : "https://\(trimmed)"),
           let host = url.host, !host.isEmpty {
            normalizedHost = host.lowercased()
        } else {
            normalizedHost = trimmed
                .replacingOccurrences(of: "https://", with: "")
                .replacingOccurrences(of: "http://", with: "")
                .split(separator: "/").first.map(String.init)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased() ?? ""
        }
        self.siteDomain = normalizedHost
        self.email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        self.cloudID = cloudID
        self.isOAuthBearer = isOAuthBearer
        self.accountID = accountID
        self.useAtlassianMCP = useAtlassianMCP
        self.oauthClientID = oauthClientID
    }
}

public enum JiraAPIClient {
    public static let browserTokenURL = URL(string: "https://id.atlassian.com/manage-profile/security/api-tokens")!
    public static let mcpServerURL = URL(string: "https://mcp.atlassian.com/v1/mcp")!
    public static let mcpRegisterURL = URL(string: "https://mcp.atlassian.com/v1/register")!
    public static let mcpAuthorizeURL = "https://mcp.atlassian.com/v1/authorize"
    public static let mcpTokenURL = URL(string: "https://mcp.atlassian.com/v1/token")!
    public static let oauthCallbackPort: UInt16 = 48291
    public static let oauthRedirectURI = "http://127.0.0.1:48291/callback"
    public static let activeSprintJQL = "assignee = currentUser() AND sprint in openSprints() ORDER BY updated DESC"

    public static func openBrowserAuthPage() {
        NSWorkspace.shared.open(browserTokenURL)
    }

    public static func saveCredentials(_ creds: JiraCredentials, token: String, refreshToken: String? = nil, keychain: KeychainStore = .shared) {
        keychain.setToken(token, for: .jira)
        if let refreshToken, !refreshToken.isEmpty {
            keychain.setSecret(refreshToken, account: "tilebar.jira.refresh_token")
        }
        if let encoded = try? JSONEncoder().encode(creds),
           let json = String(data: encoded, encoding: .utf8) {
            keychain.setSecret(json, account: "tilebar.jira.metadata")
        }
    }

    public static func loadCredentials(keychain: KeychainStore = .shared) -> JiraCredentials? {
        guard let raw = keychain.secret(account: "tilebar.jira.metadata"),
              let data = raw.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(JiraCredentials.self, from: data)
    }

    public static func loadRefreshToken(keychain: KeychainStore = .shared) -> String? {
        keychain.secret(account: "tilebar.jira.refresh_token")
    }

    public static func clearCredentials(keychain: KeychainStore = .shared) {
        keychain.removeToken(for: .jira)
        keychain.deleteSecret(account: "tilebar.jira.metadata")
        keychain.deleteSecret(account: "tilebar.jira.refresh_token")
    }

    /// Resolves the Jira Cloud `cloudId` publicly via `https://<site>/_edge/tenant_info`
    /// so Atlassian Scoped API tokens can automatically route through `https://api.atlassian.com/ex/jira/<cloudId>`.
    public static func fetchCloudID(for siteDomain: String) async -> String? {
        guard let url = URL(string: "https://\(siteDomain)/_edge/tenant_info") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cloudID = json["cloudId"] as? String, !cloudID.isEmpty else {
            return nil
        }
        return cloudID
    }

    /// Verifies Jira credentials and fetches assigned active-sprint tickets.
    /// Automatically supports both classic API tokens (`<site>.atlassian.net`) and scoped API tokens
    /// (`api.atlassian.com/ex/jira/<cloudId>`), and surfaces Atlassian's exact error message on failure.
    public static func verifyAndFetchTickets(token: String, creds: JiraCredentials) async throws -> (displayName: String, tickets: [JiraTicketItem], resolvedCreds: JiraCredentials) {
        guard !creds.siteDomain.isEmpty else {
            throw ServiceConnectionError("Enter your Jira site domain (e.g. company.atlassian.net).")
        }
        if !creds.isOAuthBearer && creds.email.isEmpty {
            throw ServiceConnectionError("Enter your Atlassian account email alongside the API token.")
        }

        var workingCreds = creds
        let authHeader = makeAuthHeader(token: token, creds: workingCreds)

        // Build candidate endpoints: direct site first, then Atlassian Cloud Gateway (required for Scoped API tokens!)
        var endpoints: [(base: String, cloudID: String?)] = []
        if workingCreds.isOAuthBearer, let cid = workingCreds.cloudID, !cid.isEmpty {
            endpoints.append(("https://api.atlassian.com/ex/jira/\(cid)/rest/api/3", cid))
        } else {
            endpoints.append(("https://\(workingCreds.siteDomain)/rest/api/3", nil))
            let resolvedCloudID: String?
            if let existing = workingCreds.cloudID, !existing.isEmpty {
                resolvedCloudID = existing
            } else {
                resolvedCloudID = await fetchCloudID(for: workingCreds.siteDomain)
            }
            if let cid = resolvedCloudID {
                endpoints.append(("https://api.atlassian.com/ex/jira/\(cid)/rest/api/3", cid))
            }
        }

        var lastError: ServiceConnectionError?

        for candidate in endpoints {
            let isGateway = candidate.cloudID != nil
            var displayName = workingCreds.email
            var detectedAccountID = workingCreds.accountID
            var myselfSucceeded = false
            var myselfError: ServiceConnectionError?

            if let myselfURL = URL(string: "\(candidate.base)/myself") {
                var myselfReq = URLRequest(url: myselfURL)
                myselfReq.setValue(authHeader, forHTTPHeaderField: "Authorization")
                myselfReq.setValue("application/json", forHTTPHeaderField: "Accept")
                myselfReq.timeoutInterval = 12
                do {
                    let (mData, mResp) = try await URLSession.shared.data(for: myselfReq)
                    let mCode = (mResp as? HTTPURLResponse)?.statusCode ?? 0
                    if (200...299).contains(mCode) {
                        myselfSucceeded = true
                        if let mJSON = try? JSONSerialization.jsonObject(with: mData) as? [String: Any] {
                            if let name = mJSON["displayName"] as? String, !name.isEmpty {
                                displayName = name
                            }
                            if let aid = mJSON["accountId"] as? String, !aid.isEmpty {
                                detectedAccountID = aid
                            }
                        }
                    } else {
                        let detail = extractJiraErrorMessage(from: mData)
                        if mCode == 401 {
                            myselfError = ServiceConnectionError("Authentication failed (HTTP 401). Check that your Atlassian email and API token match \(workingCreds.siteDomain).")
                        } else if mCode == 403 {
                            myselfError = ServiceConnectionError("Access denied (HTTP 403)\(detail.map { ": \($0)" } ?? "").")
                        } else if mCode == 404 {
                            myselfError = ServiceConnectionError("Jira site not found (HTTP 404) at \(workingCreds.siteDomain).")
                        } else {
                            myselfError = ServiceConnectionError("Jira returned HTTP \(mCode)\(detail.map { ": \($0)" } ?? "").")
                        }
                    }
                } catch {
                    myselfError = ServiceConnectionError("Could not reach \(workingCreds.siteDomain): \(error.localizedDescription)")
                }
            }

            // CRITICAL: On direct `<site>.atlassian.net`, Jira Cloud silently downgrades failed auth on
            // `/search/jql` to ANONYMOUS and returns HTTP 200 `{ issues: [] }`!
            // So if `/myself` failed on the direct endpoint, DO NOT call `/search/jql` on direct —
            // skip straight to the Atlassian Cloud Gateway (`api.atlassian.com/ex/jira/<cloudId>`),
            // which is required for Scoped API tokens and never downgrades to anonymous.
            if !isGateway && !myselfSucceeded {
                writeSanitizedJiraDebugLog("VERIFY direct /myself failed: \(myselfError?.localizedDescription ?? "unknown"); retrying gateway (hasCloudID=\(endpoints.count > 1))")
                lastError = myselfError ?? ServiceConnectionError("Authentication failed on \(workingCreds.siteDomain).")
                continue
            }

            // Now run JQL search on this authenticated endpoint (on gateway, this also works if scoped token omitted read:jira-user)
            do {
                let tickets = try await fetchTicketsOnEndpoint(
                    baseEndpoint: candidate.base,
                    authHeader: authHeader,
                    siteDomain: workingCreds.siteDomain,
                    accountID: detectedAccountID
                )
                workingCreds.cloudID = candidate.cloudID
                workingCreds.accountID = detectedAccountID
                return (displayName, tickets, workingCreds)
            } catch let err as ServiceConnectionError {
                lastError = err
            } catch {
                lastError = myselfError ?? ServiceConnectionError(error.localizedDescription)
            }
        }

        throw lastError ?? ServiceConnectionError("Could not connect to Jira.")
    }

    /// Fetches Jira tickets assigned to the current user (active sprint first, then open assigned tickets fallback).
    /// Supports Atlassian's official Remote MCP OAuth 2.1 flow (`mcp.atlassian.com`), OAuth 2.0 3LO, Scoped tokens, and Classic tokens.
    public static func fetchActiveSprintTickets(token: String, creds: JiraCredentials) async throws -> [JiraTicketItem] {
        if creds.useAtlassianMCP == true {
            let (tickets, _) = try await fetchTicketsViaAtlassianMCP(accessToken: token, creds: creds)
            return tickets
        }

        guard !creds.siteDomain.isEmpty else {
            throw ServiceConnectionError("Missing Jira site domain.")
        }

        // If credentials were saved without a verified accountID or cloudID (e.g., before gateway routing),
        // re-verify once to resolve the proper endpoint (direct vs gateway) and persist it.
        if (creds.cloudID == nil || creds.cloudID?.isEmpty == true) && (creds.accountID == nil || creds.accountID?.isEmpty == true) {
            let (_, tickets, resolvedCreds) = try await verifyAndFetchTickets(token: token, creds: creds)
            saveCredentials(resolvedCreds, token: token)
            return tickets
        }

        let baseEndpoint: String
        if let cloudID = creds.cloudID, !cloudID.isEmpty {
            baseEndpoint = "https://api.atlassian.com/ex/jira/\(cloudID)/rest/api/3"
        } else {
            baseEndpoint = "https://\(creds.siteDomain)/rest/api/3"
        }

        let authHeader = makeAuthHeader(token: token, creds: creds)
        return try await fetchTicketsOnEndpoint(
            baseEndpoint: baseEndpoint,
            authHeader: authHeader,
            siteDomain: creds.siteDomain,
            accountID: creds.accountID
        )
    }

    private static func fetchTicketsOnEndpoint(
        baseEndpoint: String,
        authHeader: String,
        siteDomain: String,
        accountID: String? = nil
    ) async throws -> [JiraTicketItem] {
        // Ordered cascade:
        // 1. Active Scrum sprint tickets assigned to current user
        // 2. Any open (non-Done) tickets assigned to current user (Kanban / backlog / non-Scrum boards)
        // 3. Any ticket assigned to current user (including recently completed)
        var queries: [String] = [
            activeSprintJQL,
            "assignee = currentUser() AND statusCategory != Done ORDER BY updated DESC",
            "assignee = currentUser() ORDER BY updated DESC"
        ]
        if let aid = accountID, !aid.isEmpty {
            let escaped = aid.replacingOccurrences(of: "\"", with: "")
            queries.append("assignee = \"\(escaped)\" AND statusCategory != Done ORDER BY updated DESC")
            queries.append("assignee = \"\(escaped)\" ORDER BY updated DESC")
        }

        var hadSuccess = false
        var lastError: ServiceConnectionError?
        let endpointKind = baseEndpoint.contains("api.atlassian.com") ? "gateway" : "direct"
        var diagLines: [String] = ["--- \(ISO8601DateFormatter().string(from: Date())) endpoint=\(endpointKind) hasAccountID=\(accountID?.isEmpty == false) ---"]

        for jql in queries {
            let (data, code) = try await runJQLSearch(baseEndpoint: baseEndpoint, authHeader: authHeader, jql: jql)
            let summary = summarizeJiraJSONForDebug(data: data)
            let redactedJQL = jql.contains("assignee = \"") ? "assignee = \"<accountId>\" ..." : jql
            diagLines.append("JQL [\(redactedJQL)] -> HTTP \(code) \(summary)")

            if (200...299).contains(code) {
                hadSuccess = true
                let parsed = parseJiraSearchPayload(data: data, siteDomain: siteDomain)
                diagLines.append("  parsedCount=\(parsed.count)")
                if !parsed.isEmpty {
                    writeSanitizedJiraDebugLog(diagLines.joined(separator: "\n"))
                    return parsed
                }
                continue
            }

            if code == 401 || code == 403 {
                writeSanitizedJiraDebugLog(diagLines.joined(separator: "\n"))
                let detail = extractJiraErrorMessage(from: data)
                throw ServiceConnectionError("Access denied (HTTP \(code))\(detail.map { ": \($0)" } ?? "").")
            }

            // HTTP 400 can happen if `sprint` field / `openSprints()` isn't enabled on this Jira tenant; continue to fallback JQL
            let detail = extractJiraErrorMessage(from: data)
            lastError = ServiceConnectionError("Jira search failed (HTTP \(code))\(detail.map { ": \($0)" } ?? "").")
        }

        if hadSuccess {
            return []
        }
        throw lastError ?? ServiceConnectionError("Jira search failed.")
    }

    private static func summarizeJiraJSONForDebug(data: Data) -> String { "" }

    private static func writeSanitizedJiraDebugLog(_ text: String) {
        // Disabled in release builds; enable locally if diagnosing Jira API responses.
    }

    private static func makeAuthHeader(token: String, creds: JiraCredentials) -> String {
        if creds.isOAuthBearer {
            return "Bearer \(token)"
        }
        let pair = "\(creds.email):\(token)"
        return "Basic \(Data(pair.utf8).base64EncodedString())"
    }

    private static func runJQLSearch(baseEndpoint: String, authHeader: String, jql: String, includeFields: Bool = true) async throws -> (Data, Int) {
        // Explicitly request "key", "summary", and "status" because Jira Cloud's
        // enhanced /rest/api/3/search/jql omits key unless requested in fields.
        var bodyObj: [String: Any] = [
            "jql": jql,
            "maxResults": 30
        ]
        if includeFields {
            bodyObj["fields"] = ["key", "summary", "status"]
        }
        let bodyData = try JSONSerialization.data(withJSONObject: bodyObj)

        // 1. Jira Cloud v3 /search/jql
        if let v3URL = URL(string: "\(baseEndpoint)/search/jql") {
            var req = URLRequest(url: v3URL)
            req.httpMethod = "POST"
            req.setValue(authHeader, forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.httpBody = bodyData
            req.timeoutInterval = 12
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code != 404 && code != 405 && code != 410 {
                return (data, code)
            }
        }

        // 2. Fallback to classic /rest/api/3/search (or /rest/api/2/search)
        if let legacyURL = URL(string: "\(baseEndpoint)/search") {
            var req = URLRequest(url: legacyURL)
            req.httpMethod = "POST"
            req.setValue(authHeader, forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.httpBody = bodyData
            req.timeoutInterval = 12
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            return (data, code)
        }

        throw ServiceConnectionError("Invalid Jira endpoint URL.")
    }

    private static func extractJiraErrorMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let errs = json["errorMessages"] as? [String], let first = errs.first, !first.isEmpty {
            return first
        }
        if let msg = json["message"] as? String, !msg.isEmpty {
            return msg
        }
        if let errDict = json["errors"] as? [String: String], let first = errDict.values.first, !first.isEmpty {
            return first
        }
        return nil
    }

    public static func parseJiraSearchPayload(data: Data, siteDomain: String) -> [JiraTicketItem] {
        guard let parsedObj = try? JSONSerialization.jsonObject(with: data) else {
            return []
        }

        let issues: [[String: Any]]
        if let root = parsedObj as? [String: Any] {
            if let arr = root["issues"] as? [[String: Any]] {
                issues = arr
            } else if let issuesDict = root["issues"] as? [String: Any],
                      let nodes = issuesDict["nodes"] as? [[String: Any]] {
                issues = nodes
            } else if let nodes = root["nodes"] as? [[String: Any]] {
                issues = nodes
            } else {
                return []
            }
        } else if let arr = parsedObj as? [[String: Any]] {
            issues = arr
        } else {
            return []
        }

        return issues.compactMap { issue in
            let fields = (issue["fields"] as? [String: Any]) ?? [:]
            let rawKey = (issue["key"] as? String)
                ?? (fields["key"] as? String)
                ?? (issue["id"] as? String).map { "#\($0)" }
            guard let key = rawKey, !key.isEmpty else { return nil }

            let summary = (fields["summary"] as? String)
                ?? (issue["summary"] as? String)
                ?? "Untitled ticket"

            let statusObj = (fields["status"] as? [String: Any]) ?? (issue["status"] as? [String: Any])
            let statusName = (statusObj?["name"] as? String)
                ?? (fields["status"] as? String)
                ?? (issue["status"] as? String)
                ?? "Open"
            let catObj = statusObj?["statusCategory"] as? [String: Any]
            let catKey = catObj?["key"] as? String
            let tone = JiraStatusTone.from(categoryKey: catKey, statusName: statusName)

            let browseKey = key.hasPrefix("#") ? String(key.dropFirst()) : key
            let issueURL: URL?
            if let directURL = issue["url"] as? String, directURL.hasPrefix("https://"), !directURL.contains("/rest/api/") {
                issueURL = URL(string: directURL)
            } else if !siteDomain.isEmpty {
                issueURL = URL(string: "https://\(siteDomain)/browse/\(browseKey)")
            } else {
                issueURL = nil
            }
            return JiraTicketItem(key: key, summary: summary, statusName: statusName, statusTone: tone, url: issueURL)
        }
    }

    // MARK: - One-Click Atlassian OAuth 2.1 Browser Sign-In (mcp.atlassian.com, same as omp / Claude / Cursor)

    /// Signs in via Atlassian's official public OAuth 2.1 Dynamic Client Registration + PKCE flow
    /// (`https://mcp.atlassian.com`) — requires NO personal API token and NO manual Client ID/Secret.
    public static func authorizeViaAtlassianMCP(preferredSite: String = "") async throws -> (accessToken: String, refreshToken: String?, creds: JiraCredentials, tickets: [JiraTicketItem]) {
        // 1. Dynamic Client Registration (RFC 7591)
        var regReq = URLRequest(url: mcpRegisterURL)
        regReq.httpMethod = "POST"
        regReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        regReq.setValue("application/json", forHTTPHeaderField: "Accept")
        regReq.timeoutInterval = 15
        let regBody: [String: Any] = [
            "client_name": "Tilebar for macOS",
            "redirect_uris": [oauthRedirectURI],
            "grant_types": ["authorization_code", "refresh_token"],
            "response_types": ["code"],
            "token_endpoint_auth_method": "none"
        ]
        regReq.httpBody = try JSONSerialization.data(withJSONObject: regBody)

        let (regData, regResp) = try await URLSession.shared.data(for: regReq)
        let regCode = (regResp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(regCode),
              let regJSON = try? JSONSerialization.jsonObject(with: regData) as? [String: Any],
              let clientID = regJSON["client_id"] as? String, !clientID.isEmpty else {
            let detail = extractJiraErrorMessage(from: regData) ?? "HTTP \(regCode)"
            throw ServiceConnectionError("Could not register OAuth client with Atlassian (\(detail)).")
        }

        // 2. PKCE S256 challenge + state
        let codeVerifier = generatePKCEVerifier()
        let codeChallenge = pkceS256Challenge(for: codeVerifier)
        let state = UUID().uuidString

        var comps = URLComponents(string: mcpAuthorizeURL)!
        comps.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: oauthRedirectURI),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        guard let authURL = comps.url else {
            throw ServiceConnectionError("Could not build Atlassian authorization URL.")
        }

        // 3. Open browser and wait for localhost callback
        let authCode = try await JiraOAuthLoopbackServer.captureAuthCode(
            port: oauthCallbackPort,
            expectedState: state,
            authorizeURL: authURL
        )

        // 4. Exchange authorization code + PKCE verifier for access + refresh tokens
        var tokenReq = URLRequest(url: mcpTokenURL)
        tokenReq.httpMethod = "POST"
        tokenReq.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        tokenReq.setValue("application/json", forHTTPHeaderField: "Accept")
        tokenReq.timeoutInterval = 15
        let formParams: [(String, String)] = [
            ("grant_type", "authorization_code"),
            ("client_id", clientID),
            ("code", authCode),
            ("redirect_uri", oauthRedirectURI),
            ("code_verifier", codeVerifier)
        ]
        tokenReq.httpBody = formURLEncoded(formParams)

        let (tokenData, tokenResp) = try await URLSession.shared.data(for: tokenReq)
        let tokenCode = (tokenResp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(tokenCode),
              let tokenJSON = try? JSONSerialization.jsonObject(with: tokenData) as? [String: Any],
              let accessToken = tokenJSON["access_token"] as? String, !accessToken.isEmpty else {
            let detail = extractJiraErrorMessage(from: tokenData) ?? "HTTP \(tokenCode)"
            throw ServiceConnectionError("Atlassian token exchange failed (\(detail)).")
        }
        let refreshToken = tokenJSON["refresh_token"] as? String

        // 5. Discover accessible Jira Cloud site & fetch active sprint tickets via MCP
        let initialCreds = JiraCredentials(
            siteDomain: preferredSite,
            email: "",
            cloudID: nil,
            isOAuthBearer: true,
            accountID: nil,
            useAtlassianMCP: true,
            oauthClientID: clientID
        )
        let (tickets, resolvedCreds) = try await fetchTicketsViaAtlassianMCP(
            accessToken: accessToken,
            creds: initialCreds,
            allowRefresh: false
        )
        return (accessToken, refreshToken, resolvedCreds, tickets)
    }

    /// Queries Atlassian's Remote MCP Server (`https://mcp.atlassian.com/v2/mcp`) using OAuth 2.1 Bearer auth,
    /// automatically refreshing the token on HTTP 401.
    public static func fetchTicketsViaAtlassianMCP(
        accessToken: String,
        creds: JiraCredentials,
        allowRefresh: Bool = true
    ) async throws -> (tickets: [JiraTicketItem], resolvedCreds: JiraCredentials) {
        do {
            return try await runMCPSearchSession(accessToken: accessToken, creds: creds)
        } catch let err as MCPHTTPAuthError where err.statusCode == 401 && allowRefresh {
            guard let clientID = creds.oauthClientID, !clientID.isEmpty,
                  let refreshToken = loadRefreshToken(), !refreshToken.isEmpty else {
                throw ServiceConnectionError("Atlassian session expired. Click Sign in with Atlassian to reconnect.")
            }
            let (newAccess, newRefresh) = try await refreshMCPAccessToken(clientID: clientID, refreshToken: refreshToken)
            let result = try await runMCPSearchSession(accessToken: newAccess, creds: creds)
            saveCredentials(result.resolvedCreds, token: newAccess, refreshToken: newRefresh ?? refreshToken)
            return result
        }
    }

    private struct MCPHTTPAuthError: LocalizedError {
        let statusCode: Int
        let message: String
        var errorDescription: String? { "Atlassian MCP authentication failed (HTTP \(statusCode)): \(message)" }
    }

    private static func refreshMCPAccessToken(clientID: String, refreshToken: String) async throws -> (accessToken: String, refreshToken: String?) {
        var req = URLRequest(url: mcpTokenURL)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 15
        req.httpBody = formURLEncoded([
            ("grant_type", "refresh_token"),
            ("client_id", clientID),
            ("refresh_token", refreshToken)
        ])
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(code),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let newToken = json["access_token"] as? String, !newToken.isEmpty else {
            throw ServiceConnectionError("Atlassian session expired. Please sign in with Atlassian again.")
        }
        return (newToken, json["refresh_token"] as? String)
    }

    private static func runMCPSearchSession(accessToken: String, creds: JiraCredentials) async throws -> (tickets: [JiraTicketItem], resolvedCreds: JiraCredentials) {
        var workingCreds = creds
        var diagLines: [String] = ["--- \(ISO8601DateFormatter().string(from: Date())) endpoint=atlassian-mcp ---"]

        // 1. MCP initialize
        let initBody: [String: Any] = [
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": [
                "protocolVersion": "2025-03-26",
                "capabilities": [String: Any](),
                "clientInfo": ["name": "Tilebar", "version": "1.0.0"]
            ]
        ]
        let (_, sessionID) = try await mcpPost(accessToken: accessToken, sessionID: nil, body: initBody)
        diagLines.append("MCP initialize -> ok hasSession=\(sessionID != nil)")

        // Best-effort initialized notification
        let notifBody: [String: Any] = ["jsonrpc": "2.0", "method": "notifications/initialized"]
        _ = try? await mcpPost(accessToken: accessToken, sessionID: sessionID, body: notifBody, expectResponse: false)

        // 2. Discover cloudId + siteDomain via getAccessibleAtlassianResources if missing
        if (workingCreds.cloudID ?? "").isEmpty || workingCreds.siteDomain.isEmpty {
            let resCall: [String: Any] = [
                "jsonrpc": "2.0",
                "id": 2,
                "method": "tools/call",
                "params": [
                    "name": "getAccessibleAtlassianResources",
                    "arguments": [String: Any]()
                ]
            ]
            let (resJSON, _) = try await mcpPost(accessToken: accessToken, sessionID: sessionID, body: resCall)
            if let text = extractMCPToolText(from: resJSON),
               let textData = text.data(using: .utf8),
               let resources = try? JSONSerialization.jsonObject(with: textData) as? [[String: Any]],
               !resources.isEmpty {
                let preferred = workingCreds.siteDomain.lowercased()
                let chosen = resources.first { item in
                    !preferred.isEmpty && ((item["url"] as? String)?.lowercased().contains(preferred) == true)
                } ?? resources.first { item in
                    let scopes = (item["scopes"] as? [String]) ?? []
                    return scopes.contains { $0.lowercased().contains("jira") }
                } ?? resources.first!

                if let cid = chosen["id"] as? String, !cid.isEmpty {
                    workingCreds.cloudID = cid
                }
                if let urlStr = chosen["url"] as? String, !urlStr.isEmpty {
                    workingCreds = JiraCredentials(
                        siteDomain: urlStr,
                        email: workingCreds.email,
                        cloudID: workingCreds.cloudID,
                        isOAuthBearer: true,
                        accountID: workingCreds.accountID,
                        useAtlassianMCP: true,
                        oauthClientID: workingCreds.oauthClientID
                    )
                }
                diagLines.append("MCP resources count=\(resources.count) resolvedCloudID=\(workingCreds.cloudID != nil) resolvedSite=\(!workingCreds.siteDomain.isEmpty)")
            }
        }

        guard let cloudID = workingCreds.cloudID, !cloudID.isEmpty else {
            writeSanitizedJiraDebugLog(diagLines.joined(separator: "\n"))
            throw ServiceConnectionError("Signed in to Atlassian, but no accessible Jira site was found.")
        }

        // 3. Query assigned tickets via searchJiraIssuesUsingJql (active sprint -> open assigned -> all assigned)
        let queries = [
            activeSprintJQL,
            "assignee = currentUser() AND statusCategory != Done ORDER BY updated DESC",
            "assignee = currentUser() ORDER BY updated DESC"
        ]

        var rpcID = 3
        for jql in queries {
            rpcID += 1
            let searchCall: [String: Any] = [
                "jsonrpc": "2.0",
                "id": rpcID,
                "method": "tools/call",
                "params": [
                    "name": "searchJiraIssuesUsingJql",
                    "arguments": [
                        "cloudId": cloudID,
                        "jql": jql,
                        "maxResults": 30,
                        "fields": ["summary", "status", "assignee"]
                    ]
                ]
            ]
            let (searchJSON, _) = try await mcpPost(accessToken: accessToken, sessionID: sessionID, body: searchCall)
            let isErr = ((searchJSON["result"] as? [String: Any])?["isError"] as? Bool) == true
            let toolText = extractMCPToolText(from: searchJSON) ?? ""
            if isErr {
                diagLines.append("MCP JQL [\(jql)] -> toolError len=\(toolText.count)")
                continue
            }
            if let textData = toolText.data(using: .utf8) {
                let parsed = parseJiraSearchPayload(data: textData, siteDomain: workingCreds.siteDomain)
                diagLines.append("MCP JQL [\(jql)] -> parsed=\(parsed.count) \(summarizeJiraJSONForDebug(data: textData))")
                if !parsed.isEmpty {
                    writeSanitizedJiraDebugLog(diagLines.joined(separator: "\n"))
                    return (parsed, workingCreds)
                }
            }
        }

        writeSanitizedJiraDebugLog(diagLines.joined(separator: "\n"))
        return ([], workingCreds)
    }

    private static func mcpPost(
        accessToken: String,
        sessionID: String?,
        body: [String: Any],
        expectResponse: Bool = true
    ) async throws -> ([String: Any], String?) {
        var req = URLRequest(url: mcpServerURL)
        req.httpMethod = "POST"
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        if let sessionID, !sessionID.isEmpty {
            req.setValue(sessionID, forHTTPHeaderField: "Mcp-Session-Id")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 20

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else {
            throw ServiceConnectionError("Invalid response from Atlassian MCP.")
        }
        if http.statusCode == 401 {
            throw MCPHTTPAuthError(statusCode: 401, message: "Unauthorized")
        }
        guard (200...299).contains(http.statusCode) else {
            let detail = extractJiraErrorMessage(from: data) ?? "HTTP \(http.statusCode)"
            throw ServiceConnectionError("Atlassian MCP returned \(detail).")
        }

        let nextSession = http.value(forHTTPHeaderField: "Mcp-Session-Id") ?? sessionID
        if !expectResponse || data.isEmpty {
            return ([:], nextSession)
        }

        // Handle either direct JSON or text/event-stream (SSE `data: {...}`)
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return (json, nextSession)
        }
        if let rawText = String(data: data, encoding: .utf8) {
            var lastParsed: [String: Any]?
            for line in rawText.components(separatedBy: .newlines) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix("data:") else { continue }
                let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                guard !payload.isEmpty, payload != "[DONE]",
                      let pData = payload.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: pData) as? [String: Any] else { continue }
                lastParsed = obj
                if obj["result"] != nil || obj["error"] != nil {
                    return (obj, nextSession)
                }
            }
            if let lastParsed { return (lastParsed, nextSession) }
        }
        return ([:], nextSession)
    }

    private static func extractMCPToolText(from rpcResponse: [String: Any]) -> String? {
        guard let result = rpcResponse["result"] as? [String: Any],
              let content = result["content"] as? [[String: Any]] else {
            return nil
        }
        let texts = content.compactMap { item -> String? in
            guard (item["type"] as? String) == "text" else { return nil }
            return item["text"] as? String
        }
        return texts.isEmpty ? nil : texts.joined(separator: "\n")
    }

    private static func generatePKCEVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URLEncode(Data(bytes))
    }

    private static func pkceS256Challenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return base64URLEncode(Data(digest))
    }

    private static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func formURLEncoded(_ pairs: [(String, String)]) -> Data {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=")
        let joined = pairs.map { key, value in
            let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(k)=\(v)"
        }.joined(separator: "&")
        return Data(joined.utf8)
    }

    // MARK: - Atlassian OAuth 2.0 (3LO) Localhost Callback Flow (Custom OAuth App)

    public static func authorizeViaOAuth2(clientID: String, clientSecret: String) async throws -> (token: String, creds: JiraCredentials) {
        let state = UUID().uuidString
        let scopes = "read:jira-work read:jira-user offline_access"
        let encodedScope = scopes.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let encodedRedirect = oauthRedirectURI.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""

        let authURLStr = "https://auth.atlassian.com/authorize?audience=api.atlassian.com&client_id=\(clientID)&scope=\(encodedScope)&redirect_uri=\(encodedRedirect)&state=\(state)&response_type=code&prompt=consent"
        guard let authURL = URL(string: authURLStr) else { throw URLError(.badURL) }

        let code = try await JiraOAuthLoopbackServer.captureAuthCode(
            port: oauthCallbackPort,
            expectedState: state,
            authorizeURL: authURL
        )

        // Exchange authorization code for Bearer token
        var tokenReq = URLRequest(url: URL(string: "https://auth.atlassian.com/oauth/token")!)
        tokenReq.httpMethod = "POST"
        tokenReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: String] = [
            "grant_type": "authorization_code",
            "client_id": clientID,
            "client_secret": clientSecret,
            "code": code,
            "redirect_uri": oauthRedirectURI
        ]
        tokenReq.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (tokenData, tokenResp) = try await URLSession.shared.data(for: tokenReq)
        guard (tokenResp as? HTTPURLResponse)?.statusCode == 200,
              let tokenJSON = try JSONSerialization.jsonObject(with: tokenData) as? [String: Any],
              let accessToken = tokenJSON["access_token"] as? String else {
            throw URLError(.userAuthenticationRequired)
        }

        // Resolve the user's primary Jira Cloud site & cloudId
        var resReq = URLRequest(url: URL(string: "https://api.atlassian.com/oauth/token/accessible-resources")!)
        resReq.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        resReq.setValue("application/json", forHTTPHeaderField: "Accept")
        let (resData, _) = try await URLSession.shared.data(for: resReq)
        let resources = (try? JSONSerialization.jsonObject(with: resData) as? [[String: Any]]) ?? []
        let primary = resources.first
        let cloudID = primary?["id"] as? String
        let siteURL = (primary?["url"] as? String) ?? ""
        let creds = JiraCredentials(siteDomain: siteURL, email: "", cloudID: cloudID, isOAuthBearer: true)
        return (accessToken, creds)
    }
}

/// Temporary single-shot localhost HTTP listener (`127.0.0.1:48291`) to receive Atlassian OAuth browser redirects.
private final class JiraOAuthLoopbackServer: @unchecked Sendable {
    static func captureAuthCode(port: UInt16, expectedState: String, authorizeURL: URL) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let queue = DispatchQueue(label: "com.tilebar.jira.oauth")
            guard let nwPort = NWEndpoint.Port(rawValue: port),
                  let listener = try? NWListener(using: .tcp, on: nwPort) else {
                continuation.resume(throwing: ServiceConnectionError("Local OAuth callback port \(port) is busy. Please try again."))
                return
            }

            var didComplete = false
            func finish(_ result: Result<String, Error>) {
                guard !didComplete else { return }
                didComplete = true
                listener.cancel()
                continuation.resume(with: result)
            }

            listener.newConnectionHandler = { conn in
                conn.start(queue: queue)
                conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { data, _, _, _ in
                    guard let data, let raw = String(data: data, encoding: .utf8),
                          let firstLine = raw.split(separator: "\r\n").first else {
                        conn.cancel()
                        return
                    }
                    let parts = firstLine.split(separator: " ")
                    guard parts.count >= 2 else {
                        conn.cancel()
                        return
                    }
                    let pathAndQuery = String(parts[1])
                    if pathAndQuery.hasPrefix("/favicon") {
                        let notFound = "HTTP/1.1 404 Not Found\r\nConnection: close\r\n\r\n"
                        conn.send(content: Data(notFound.utf8), completion: .contentProcessed { _ in conn.cancel() })
                        return
                    }

                    let comps = URLComponents(string: "http://127.0.0.1\(pathAndQuery)")
                    let code = comps?.queryItems?.first(where: { $0.name == "code" })?.value
                    let state = comps?.queryItems?.first(where: { $0.name == "state" })?.value
                    let oauthErr = comps?.queryItems?.first(where: { $0.name == "error_description" })?.value
                        ?? comps?.queryItems?.first(where: { $0.name == "error" })?.value

                    let ok = (code != nil && state == expectedState)
                    let title = ok ? "Jira connected to Tilebar" : "Authorization cancelled"
                    let bodyMsg = ok ? "You can close this tab and return to Tilebar." : (oauthErr ?? "Please return to Tilebar and try again.")
                    let html = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nConnection: close\r\n\r\n<html><body style='font-family:-apple-system;background:#111;color:#fff;text-align:center;padding-top:80px'><h2>\(title)</h2><p>\(bodyMsg)</p></body></html>"
                    conn.send(content: Data(html.utf8), completion: .contentProcessed { _ in
                        conn.cancel()
                    })

                    if let code, state == expectedState {
                        finish(.success(code))
                    } else {
                        finish(.failure(ServiceConnectionError(oauthErr ?? "Atlassian authorization was not completed.")))
                    }
                }
            }

            listener.stateUpdateHandler = { state in
                if case .ready = state {
                    DispatchQueue.main.async {
                        NSWorkspace.shared.open(authorizeURL)
                    }
                } else if case .failed(let err) = state {
                    finish(.failure(err))
                }
            }

            listener.start(queue: queue)

            // Timeout after 3 minutes so the port never stays bound
            queue.asyncAfter(deadline: .now() + 180) {
                finish(.failure(ServiceConnectionError("Timed out waiting for Atlassian browser sign-in.")))
            }
        }
    }
}
