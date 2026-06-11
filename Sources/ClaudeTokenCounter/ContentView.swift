import SwiftUI

struct ContentView: View {
    @EnvironmentObject var monitor: UsageMonitor

    var body: some View {
        GlassEffectContainer(spacing: 14) {
            VStack(spacing: 14) {
                header
                if let note = monitor.statusNote {
                    statusBanner(note)
                }
                if monitor.hasError {
                    errorCard
                } else {
                    ring
                    windowsCard
                }
                controls
                footer
            }
            .padding(16)
        }
        .frame(width: 320)
        .background(.black.opacity(0.20))
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "brain.head.profile")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
            Text("Claude Usage")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
            Spacer()
            if monitor.isFetching {
                ProgressView().controlSize(.small)
            }
        }
    }

    // MARK: Ring (headline window)

    private var ring: some View {
        let head = monitor.headline
        return ProgressRing(
            fraction: monitor.headlineFraction,
            percent: monitor.headlinePercent,
            caption: head?.label ?? "—",
            tint: UsageColor.tint(for: monitor.headlineFraction)
        )
        .frame(width: 132, height: 132)
        .padding(.vertical, 2)
        .opacity(monitor.isStale ? 0.55 : 1)
    }

    // MARK: All windows

    private var windowsCard: some View {
        VStack(spacing: 12) {
            ForEach(monitor.snapshot.windows) { w in
                WindowRow(window: w)
            }
        }
        .padding(12)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func statusBanner(_ note: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 10, weight: .semibold))
            Text(note)
                .font(.system(size: 10, weight: .medium))
            Spacer()
        }
        .foregroundStyle(.orange)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: Capsule())
    }

    private var errorCard: some View {
        VStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 20))
                .foregroundStyle(.orange)
            Text(monitor.snapshot.error ?? "Unavailable")
                .font(.system(size: 12))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Alert at")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("", selection: $monitor.notifyThreshold) {
                    Text("50%").tag(50.0)
                    Text("70%").tag(70.0)
                    Text("80%").tag(80.0)
                    Text("90%").tag(90.0)
                }
                .labelsHidden()
                .frame(width: 80)
            }
            HStack {
                Text("Refresh")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("", selection: $monitor.refreshInterval) {
                    Text("2m").tag(120.0)
                    Text("5m").tag(300.0)
                    Text("10m").tag(600.0)
                    Text("15m").tag(900.0)
                }
                .labelsHidden()
                .frame(width: 80)
            }
        }
        .padding(12)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 10) {
            Text(updatedText)
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
            Spacer()
            Button { monitor.refreshNow() } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.glass)
            .help("Refresh now")

            Button { NSApplication.shared.terminate(nil) } label: {
                Image(systemName: "power")
            }
            .buttonStyle(.glass)
            .help("Quit")
        }
    }

    private var updatedText: String {
        guard monitor.snapshot.fetchedAt != .distantPast else { return "—" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return "Updated \(f.string(from: monitor.snapshot.fetchedAt))"
    }
}

// MARK: - Progress ring

struct ProgressRing: View {
    let fraction: Double
    let percent: Int
    let caption: String
    let tint: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.10), lineWidth: 12)
            Circle()
                .trim(from: 0, to: min(max(fraction, 0), 1))
                .stroke(
                    AngularGradient(colors: [tint.opacity(0.7), tint], center: .center),
                    style: StrokeStyle(lineWidth: 12, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: tint.opacity(0.5), radius: 6)
                .animation(.smooth(duration: 0.5), value: fraction)
            VStack(spacing: 1) {
                Text("\(min(percent, 999))%")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text(caption)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Per-window row

struct WindowRow: View {
    let window: RateWindow

    private var fraction: Double { min(max(window.utilization / 100, 0), 1) }
    private var tint: Color { UsageColor.tint(for: window.utilization / 100) }

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text(window.label)
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Text("\(Int(window.utilization.rounded()))%")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(tint)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.10))
                    Capsule().fill(tint)
                        .frame(width: max(4, geo.size.width * fraction))
                }
            }
            .frame(height: 6)
            HStack {
                Spacer()
                Text("resets \(UsageMonitor.relativeReset(window.resetsAt))")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}
