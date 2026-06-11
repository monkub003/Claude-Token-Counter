import SwiftUI

@main
struct ClaudeTokenCounterApp: App {
    @StateObject private var monitor = UsageMonitor()

    init() {
        // Diagnostic: `ClaudeTokenCounter --dump` runs one real fetch through the
        // production Keychain→API→parse path, prints it, and exits. No UI.
        if CommandLine.arguments.contains("--dump") {
            let sem = DispatchSemaphore(value: 0)
            Task.detached {
                switch await RateLimitClient().fetch() {
                case .rateLimited:
                    print("RATE LIMITED (HTTP 429)")
                case .failure(let err):
                    print("ERROR: \(err)")
                case .success(let snap):
                    if let err = snap.error { print(err) }
                    for w in snap.windows {
                        print(String(format: "%-22@ %5.1f%%  resets %@",
                                     w.label as NSString, w.utilization,
                                     UsageMonitor.relativeReset(w.resetsAt)))
                    }
                }
                sem.signal()
            }
            sem.wait()
            exit(0)
        }
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView()
                .environmentObject(monitor)
                .task { monitor.start() }
        } label: {
            MenuBarLabel(monitor: monitor)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Compact status-bar label: a gauge glyph plus the live percentage of the
/// most-utilized limit, tinted by how close it is to the cap.
struct MenuBarLabel: View {
    @ObservedObject var monitor: UsageMonitor

    private var symbol: String {
        if monitor.hasError { return "exclamationmark.triangle" }
        switch monitor.headlineFraction {
        case ..<0.5:  return "gauge.with.dots.needle.0percent"
        case ..<0.8:  return "gauge.with.dots.needle.50percent"
        case ..<1.0:  return "gauge.with.dots.needle.67percent"
        default:      return "gauge.with.dots.needle.100percent"
        }
    }

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
            if !monitor.hasError {
                Text("\(min(monitor.headlinePercent, 999))%")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
        }
        .foregroundStyle(monitor.hasError ? .secondary : UsageColor.tint(for: monitor.headlineFraction))
    }
}

enum UsageColor {
    static func tint(for fraction: Double) -> Color {
        switch fraction {
        case ..<0.5:  return .green
        case ..<0.8:  return .yellow
        case ..<1.0:  return .orange
        default:      return .red
        }
    }
}
