import Foundation
import Combine
import AppKit
import UserNotifications

/// Polls the live usage endpoint, publishes the snapshot, and fires a
/// notification when any window crosses the alert threshold. Main-actor bound;
/// the network/Keychain work happens on the `RateLimitClient` actor so the UI
/// never blocks.
@MainActor
final class UsageMonitor: ObservableObject {
    @Published private(set) var snapshot = UsageSnapshot()
    @Published private(set) var isFetching = false
    /// Non-nil when the last fetch failed but we're still showing prior data.
    @Published private(set) var statusNote: String? = nil
    @Published private(set) var isStale = false

    @Published var refreshInterval: Double {
        didSet { defaults.set(refreshInterval, forKey: Keys.refreshInterval); startTimer() }
    }
    @Published var notifyThreshold: Double {
        didSet { defaults.set(notifyThreshold, forKey: Keys.notifyThreshold); evaluateNotifications() }
    }

    private enum Keys {
        static let refreshInterval = "refreshInterval"
        static let notifyThreshold = "notifyThreshold"
    }

    private let client = RateLimitClient()
    private let defaults = UserDefaults.standard
    private var timer: Timer?
    private var notified: Set<String> = []   // windows currently over threshold

    // Backoff state — protects the usage endpoint after a 429.
    private var backoffStep = 0
    private var nextAllowedFetch: Date = .distantPast
    private var lastAttempt: Date = .distantPast
    private static let baseBackoff: Double = 120     // 2 min
    private static let maxBackoff: Double = 1800      // 30 min

    /// The most-utilized window — the binding constraint, shown in the menu bar.
    var headline: RateWindow? {
        snapshot.windows.max { $0.utilization < $1.utilization }
    }
    var headlinePercent: Int { Int((headline?.utilization ?? 0).rounded()) }
    var headlineFraction: Double { (headline?.utilization ?? 0) / 100 }
    var hasError: Bool { snapshot.error != nil }

    init() {
        let savedInterval = defaults.object(forKey: Keys.refreshInterval) as? Double ?? 300
        refreshInterval = max(120, savedInterval)
        notifyThreshold = defaults.object(forKey: Keys.notifyThreshold) as? Double ?? 80
    }

    func start() {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound]) { _, _ in }
        startTimer()
        refreshNow()
    }

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.fetch(manual: false) }
        }
        RunLoop.main.add(t, forMode: .common)
        t.tolerance = refreshInterval * 0.2   // let the OS coalesce wakeups → less power
        timer = t
    }

    /// Manual refresh (button). Bypasses backoff but is throttled to avoid
    /// hammering the endpoint on repeated clicks.
    func refreshNow() {
        Task { await fetch(manual: true) }
    }

    private func fetch(manual: Bool) async {
        guard !isFetching else { return }
        let now = Date()
        if manual {
            if now.timeIntervalSince(lastAttempt) < 15 { return }
        } else if now < nextAllowedFetch {
            return   // still backing off from a 429
        }
        lastAttempt = now
        isFetching = true
        defer { isFetching = false }

        switch await client.fetch() {
        case .success(let snap):
            snapshot = snap
            isStale = false
            statusNote = nil
            backoffStep = 0
            nextAllowedFetch = .distantPast
            evaluateNotifications()

        case .rateLimited:
            backoffStep = min(backoffStep + 1, 5)
            let delay = min(Self.baseBackoff * pow(2, Double(backoffStep - 1)), Self.maxBackoff)
            nextAllowedFetch = Date().addingTimeInterval(delay)
            degrade("Rate-limited · retry in \(Int((delay / 60).rounded()))m")

        case .failure(let message):
            degrade(message)
        }
    }

    /// Keep showing the last good snapshot (marked stale) on a transient error;
    /// only surface a full error screen when we have nothing to show.
    private func degrade(_ message: String) {
        if snapshot.windows.isEmpty {
            snapshot = UsageSnapshot(error: message)
            isStale = false
            statusNote = nil
        } else {
            isStale = true
            statusNote = message
        }
    }

    // MARK: - Notifications

    private func evaluateNotifications() {
        for w in snapshot.windows {
            if w.utilization >= notifyThreshold {
                if notified.insert(w.key).inserted {
                    postNotification(
                        title: "Claude usage at \(Int(w.utilization.rounded()))%",
                        body: "\(w.label) limit · resets \(UsageMonitor.relativeReset(w.resetsAt))"
                    )
                }
            } else {
                notified.remove(w.key)
            }
        }
    }

    private func postNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        )
    }

    // MARK: - Formatting

    /// e.g. "in 2h 13m" / "in 3d 4h".
    nonisolated static func relativeReset(_ date: Date?) -> String {
        guard let date else { return "—" }
        let secs = Int(date.timeIntervalSinceNow)
        if secs <= 0 { return "now" }
        let d = secs / 86_400, h = (secs % 86_400) / 3600, m = (secs % 3600) / 60
        if d > 0 { return "in \(d)d \(h)h" }
        if h > 0 { return "in \(h)h \(m)m" }
        return "in \(m)m"
    }
}
