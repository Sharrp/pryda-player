import SwiftUI

struct StatsView: View {
    let store: StatsStore
    let nameResolver: (String) -> String

    @State private var period: StatsPeriod = .thisWeek
    @State private var ordering: TopTrackOrdering = .qualifiedPlays
    @State private var totals: StatsTotals = .empty
    @State private var topTracks: [TopTrackRow] = []
    @State private var mostSkipped: [SkippedTrackRow] = []
    @State private var hourly: [Double] = Array(repeating: 0, count: 24)
    @State private var hasLoaded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                periodPicker
                if hasLoaded && totals.attemptCount == 0 {
                    zeroState
                } else {
                    totalsPanel
                    topTracksPanel
                    skippedPanel
                    hourlyPanel
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 20)
        }
        .background(PrydaTheme.background)
        .foregroundStyle(PrydaTheme.ink)
        .navigationTitle("Stats")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: TaskKey(period: period, ordering: ordering)) {
            await reload()
        }
    }

    // MARK: - Period

    private var periodPicker: some View {
        Menu {
            Section("Calendar") {
                button(.today)
                button(.thisWeek)
                button(.thisMonth)
            }
            Section("Rolling") {
                button(.rollingDay)
                button(.rollingWeek)
                button(.rollingMonth)
            }
            Section {
                button(.allTime)
            }
        } label: {
            HStack(spacing: 6) {
                Text(period.label)
                    .font(.callout.weight(.medium))
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(PrydaTheme.surface, in: Capsule())
            .foregroundStyle(PrydaTheme.ink)
        }
    }

    private func button(_ p: StatsPeriod) -> some View {
        Button {
            period = p
        } label: {
            HStack {
                Text(p.label)
                if p == period { Image(systemName: "checkmark") }
            }
        }
    }

    // MARK: - Panels

    private var totalsPanel: some View {
        card(title: "Totals") {
            VStack(spacing: 12) {
                statRow("Listening", value: formatDuration(totals.audibleSeconds))
                statRow("Qualified Plays", value: "\(totals.qualifiedPlays)")
                statRow("Completed", value: "\(totals.completedPlays)")
                statRow("Unique Tracks", value: "\(totals.uniqueTracks)")
            }
        }
    }

    private var topTracksPanel: some View {
        card(title: "Top Tracks", trailing: AnyView(orderingToggle)) {
            if topTracks.isEmpty {
                emptyLine("Not enough plays yet.")
            } else {
                VStack(spacing: 10) {
                    ForEach(Array(topTracks.enumerated()), id: \.element.id) { index, row in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text("\(index + 1)")
                                .font(.callout.monospacedDigit())
                                .foregroundStyle(PrydaTheme.inkDim)
                                .frame(width: 18, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(nameResolver(row.trackPath))
                                    .font(.callout)
                                    .lineLimit(2)
                                Text(topSubtitle(row))
                                    .font(.caption)
                                    .foregroundStyle(PrydaTheme.inkDim)
                            }
                            Spacer(minLength: 8)
                            Text(topPrimaryStat(row))
                                .font(.callout.monospacedDigit().weight(.semibold))
                                .foregroundStyle(PrydaTheme.accent)
                        }
                    }
                }
            }
        }
    }

    private var orderingToggle: some View {
        Picker("Order", selection: $ordering) {
            ForEach(TopTrackOrdering.allCases, id: \.self) { value in
                Text(value.label).tag(value)
            }
        }
        .pickerStyle(.menu)
        .tint(PrydaTheme.accent)
    }

    private var skippedPanel: some View {
        card(title: "Most Skipped") {
            if mostSkipped.isEmpty {
                emptyLine("No skips in this window.")
            } else {
                VStack(spacing: 10) {
                    ForEach(mostSkipped) { row in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(nameResolver(row.trackPath))
                                    .font(.callout)
                                    .lineLimit(2)
                                Text("\(row.intentionalSkips) of \(row.attempts) attempts")
                                    .font(.caption)
                                    .foregroundStyle(PrydaTheme.inkDim)
                            }
                            Spacer(minLength: 8)
                            Text("\(Int((row.skipRate * 100).rounded()))%")
                                .font(.callout.monospacedDigit().weight(.semibold))
                                .foregroundStyle(PrydaTheme.accent)
                        }
                    }
                }
            }
        }
    }

    private var hourlyPanel: some View {
        card(title: "By Hour of Day") {
            if hourly.allSatisfy({ $0 == 0 }) {
                emptyLine("No listening in this window.")
            } else {
                HourlyHistogram(values: hourly)
            }
        }
    }

    private var zeroState: some View {
        VStack(spacing: 14) {
            Image(systemName: "chart.bar.fill")
                .font(.system(size: 36))
                .foregroundStyle(PrydaTheme.accent)
            Text("No listening yet")
                .font(.headline)
            Text("Stats start showing up after you play a few tracks. Anything under 5 seconds is ignored.")
                .font(.callout)
                .foregroundStyle(PrydaTheme.inkDim)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .background(PrydaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Helpers

    private func card<Content: View>(
        title: String,
        trailing: AnyView? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PrydaTheme.inkDim)
                    .textCase(.uppercase)
                Spacer()
                if let trailing { trailing }
            }
            content()
        }
        .padding(16)
        .background(PrydaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func statRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(PrydaTheme.inkDim)
            Spacer()
            Text(value)
                .font(.callout.monospacedDigit().weight(.semibold))
        }
    }

    private func emptyLine(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(PrydaTheme.inkDim)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func topPrimaryStat(_ row: TopTrackRow) -> String {
        switch ordering {
        case .qualifiedPlays: return "\(row.qualifiedPlays)"
        case .audibleTime: return formatDuration(row.audibleSeconds, compact: true)
        }
    }

    private func topSubtitle(_ row: TopTrackRow) -> String {
        switch ordering {
        case .qualifiedPlays:
            return "\(formatDuration(row.audibleSeconds, compact: true)) · \(row.attempts) attempts"
        case .audibleTime:
            return "\(row.qualifiedPlays) qualified · \(row.attempts) attempts"
        }
    }

    private func formatDuration(_ seconds: Double, compact: Bool = false) -> String {
        let total = Int(seconds.rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return compact ? "\(hours)h \(minutes)m" : String(format: "%dh %dm", hours, minutes)
        }
        if minutes > 0 {
            return compact ? "\(minutes)m" : "\(minutes)m \(secs)s"
        }
        return "\(secs)s"
    }

    private func reload() async {
        let windowStart = period.windowStart()
        do {
            let t = try await store.totals(windowStart: windowStart)
            let top = try await store.topTracks(windowStart: windowStart, ordering: ordering, limit: 5)
            let skip = try await store.mostSkipped(windowStart: windowStart, minAttempts: 3, limit: 5)
            let h = try await store.hourlyAudibleSeconds(windowStart: windowStart)
            totals = t
            topTracks = top
            mostSkipped = skip
            hourly = h
        } catch {
            AppLogger.stats.error("Stats query failed: \(error.localizedDescription, privacy: .public)")
            totals = .empty
            topTracks = []
            mostSkipped = []
            hourly = Array(repeating: 0, count: 24)
        }
        hasLoaded = true
    }

    private struct TaskKey: Hashable {
        let period: StatsPeriod
        let ordering: TopTrackOrdering
    }
}

private struct HourlyHistogram: View {
    let values: [Double]

    var body: some View {
        let maxValue = max(values.max() ?? 1, 1)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<24, id: \.self) { hour in
                    let normalized = values[hour] / maxValue
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(values[hour] > 0 ? PrydaTheme.accent : PrydaTheme.inkFaint)
                        .frame(maxWidth: .infinity)
                        .frame(height: CGFloat(max(normalized, 0.02)) * 96)
                }
            }
            .frame(height: 96)
            HStack {
                hourLabel(0)
                Spacer()
                hourLabel(6)
                Spacer()
                hourLabel(12)
                Spacer()
                hourLabel(18)
                Spacer()
                hourLabel(23)
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(PrydaTheme.inkDim)
        }
    }

    private func hourLabel(_ hour: Int) -> some View {
        Text(String(format: "%02d", hour))
    }
}
