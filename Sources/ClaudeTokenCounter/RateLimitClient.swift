import Foundation

/// One rate-limit window as reported by Claude's usage endpoint.
struct RateWindow: Sendable, Identifiable {
    let key: String
    let label: String
    let utilization: Double      // percent, 0…100+
    let resetsAt: Date?
    var id: String { key }
}

struct UsageSnapshot: Sendable {
    var windows: [RateWindow] = []
    var error: String? = nil
    var fetchedAt: Date = .distantPast
}

/// Outcome of a fetch, so the monitor can keep the last good snapshot on a
/// transient error instead of blanking the UI.
enum FetchResult: Sendable {
    case success(UsageSnapshot)
    case rateLimited
    case failure(String)
}

/// Fetches the live rate-limit utilization from the same endpoint Claude Code
/// uses, authenticating with the OAuth token stored in the login Keychain.
/// These are the exact percentages shown in Claude's settings — no local
/// approximation.
actor RateLimitClient {
    private let endpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!
    private var cachedToken: String?

    func fetch() async -> FetchResult {
        guard let token = loadToken() else {
            return .failure("Sign in with Claude Code first")
        }
        do {
            var (data, code) = try await request(token: token)
            if code == 401 {
                // Cached token likely stale — re-read (Claude Code refreshes it).
                cachedToken = nil
                if let fresh = loadToken(), fresh != token {
                    (data, code) = try await request(token: fresh)
                }
            }
            switch code {
            case 200: return .success(parse(data))
            case 429: return .rateLimited
            case 401: return .failure("Session expired — open Claude Code")
            default:  return .failure("Usage API error (\(code))")
            }
        } catch {
            return .failure("Network unavailable")
        }
    }

    // MARK: - Keychain

    private func loadToken() -> String? {
        if let cachedToken { return cachedToken }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["find-generic-password", "-s", "Claude Code-credentials", "-w"]
        let out = Pipe()
        process.standardOutput = out
        process.standardError = Pipe()
        guard (try? process.run()) != nil else { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = obj["claudeAiOauth"] as? [String: Any],
              let accessToken = oauth["accessToken"] as? String else { return nil }
        cachedToken = accessToken
        return accessToken
    }

    // MARK: - Networking

    private func request(token: String) async throws -> (Data, Int) {
        var req = URLRequest(url: endpoint)
        req.httpMethod = "GET"
        req.timeoutInterval = 15
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (data, resp) = try await URLSession.shared.data(for: req)
        return (data, (resp as? HTTPURLResponse)?.statusCode ?? 0)
    }

    // MARK: - Parsing

    private static let labels: [(String, String)] = [
        ("five_hour", "Session · 5h"),
        ("seven_day", "Week · all models"),
        ("seven_day_opus", "Week · Opus"),
        ("seven_day_sonnet", "Week · Sonnet"),
    ]

    private func parse(_ data: Data) -> UsageSnapshot {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return UsageSnapshot(error: "Unexpected response")
        }
        let isoFractional = ISO8601DateFormatter()
        isoFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoPlain = ISO8601DateFormatter()
        isoPlain.formatOptions = [.withInternetDateTime]
        func parseDate(_ any: Any?) -> Date? {
            guard let s = any as? String else { return nil }
            return isoFractional.date(from: s) ?? isoPlain.date(from: s)
        }

        var windows: [RateWindow] = []
        for (key, label) in Self.labels {
            guard let w = obj[key] as? [String: Any],
                  let util = (w["utilization"] as? NSNumber)?.doubleValue else { continue }
            windows.append(RateWindow(key: key, label: label,
                                      utilization: util, resetsAt: parseDate(w["resets_at"])))
        }
        if windows.isEmpty {
            return UsageSnapshot(error: "No active limits reported", fetchedAt: Date())
        }
        return UsageSnapshot(windows: windows, fetchedAt: Date())
    }
}
