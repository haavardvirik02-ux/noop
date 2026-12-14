import WidgetKit
import SwiftUI
import ActivityKit
import StrandDesign

/// Live Activity for an active live-HR session — shown on the Lock Screen and in the Dynamic Island.
struct NOOPLiveActivity: Widget {
    /// The heart rate to draw: none once iOS has marked the banner stale. Each push is fresh for 30 s
    /// (`LiveActivityController.staleAfter`) and NOOP re-pushes a steady number well inside that, so a stale banner
    /// means the readings stopped — the strap off the wrist, or out of reach — even while NOOP itself is asleep and
    /// cannot say so: iOS redraws the banner at the stale date on its own.
    static func shownBpm(_ context: ActivityViewContext<NOOPActivityAttributes>) -> Int? {
        context.isStale ? nil : context.state.bpm
    }

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NOOPActivityAttributes.self) { context in
            // Lock Screen / banner presentation: the workout readout while a workout runs, else live HR.
            if context.state.isWorkout {
                WorkoutBanner(state: context.state, bpm: Self.shownBpm(context))
                    .padding()
                    .activityBackgroundTint(StrandPalette.surfaceBase)
                    .activitySystemActionForegroundColor(StrandPalette.textPrimary)
            } else {
            HStack(spacing: 14) {
                Image(systemName: "waveform.path.ecg")
                    .font(.title2)
                    .foregroundStyle(StrandPalette.statusCritical)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.title)
                        .font(.caption).foregroundStyle(StrandPalette.textSecondary)
                    Text("\(Self.shownBpm(context).map(String.init) ?? "–") bpm")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(StrandPalette.textPrimary)
                }
                Spacer()
                // Charge + Effort (#446) on the banner, mirroring the Dynamic Island expanded stats.
                HStack(spacing: 12) {
                    if let r = context.state.recovery {
                        bannerStat(label: "Charge", value: "\(r)%")
                    }
                    if let e = context.state.effort {
                        bannerStat(label: "Effort", value: "\(e)")
                    }
                }
            }
            .padding()
            .activityBackgroundTint(StrandPalette.surfaceBase)
            .activitySystemActionForegroundColor(StrandPalette.textPrimary)
            }
        } dynamicIsland: { context in
            if context.state.isWorkout {
                return Self.workoutIsland(context)
            }
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("\(Self.shownBpm(context).map(String.init) ?? "–")", systemImage: "heart.fill")
                        .foregroundStyle(StrandPalette.statusCritical)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    // Charge + Effort (#446) — one more stat alongside the leading live HR.
                    HStack(spacing: 10) {
                        if let r = context.state.recovery {
                            statColumn(label: "Charge", value: "\(r)%")
                        }
                        if let e = context.state.effort {
                            statColumn(label: "Effort", value: "\(e)")
                        }
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.attributes.title).font(.caption).foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: "heart.fill").foregroundStyle(StrandPalette.statusCritical)
            } compactTrailing: {
                Text("\(Self.shownBpm(context).map(String.init) ?? "–")")
            } minimal: {
                Image(systemName: "heart.fill").foregroundStyle(StrandPalette.statusCritical)
            }
        }
    }

    /// The Dynamic Island while a workout runs: HR + zone and the clock, Stop in the expanded view.
    static func workoutIsland(_ context: ActivityViewContext<NOOPActivityAttributes>) -> DynamicIsland {
        let state = context.state
        let bpm = shownBpm(context)
        let tint = WorkoutBanner.zoneTint(state.workoutZone)
        return DynamicIsland {
            DynamicIslandExpandedRegion(.leading) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("\(bpm.map(String.init) ?? "–")", systemImage: "heart.fill")
                        .font(.headline)
                        .foregroundStyle(tint)
                    Text(WorkoutBanner.zoneText(state.workoutZone))
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            DynamicIslandExpandedRegion(.trailing) {
                VStack(alignment: .trailing, spacing: 2) {
                    WorkoutBanner.clock(state).font(.headline.monospacedDigit())
                    if let kcal = state.workoutKcal {
                        Text("\(kcal) kcal").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            DynamicIslandExpandedRegion(.bottom) {
                WorkoutBanner.stopButton
            }
        } compactLeading: {
            HStack(spacing: 3) {
                Image(systemName: "heart.fill")
                Text("\(bpm.map(String.init) ?? "–")")
            }
            .foregroundStyle(tint)
        } compactTrailing: {
            WorkoutBanner.clock(state)
                .monospacedDigit()
                .frame(maxWidth: 52)
        } minimal: {
            Image(systemName: "figure.run").foregroundStyle(tint)
        }
    }
}

/// The Lock Screen banner while a workout runs: heart rate and zone, the workout clock, estimated calories,
/// and a Stop button that ends and saves the workout without opening NOOP (`StopWorkoutIntent`).
private struct WorkoutBanner: View {
    let state: NOOPActivityAttributes.ContentState
    let bpm: Int?

    var body: some View {
        let tint = Self.zoneTint(state.workoutZone)
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label(state.workoutSport ?? "", systemImage: "figure.run")
                    .font(.caption)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .lineLimit(1)
                Spacer()
                Self.clock(state)
                    .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(StrandPalette.textPrimary)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 120, alignment: .trailing)
            }
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: "heart.fill").font(.headline).foregroundStyle(tint)
                        Text(bpm.map(String.init) ?? "–")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(StrandPalette.textPrimary)
                        Text("bpm").font(.caption).foregroundStyle(StrandPalette.textSecondary)
                    }
                    Text(Self.zoneText(state.workoutZone))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(tint)
                }
                Spacer()
                bannerStat(label: "Calories", value: state.workoutKcal.map { "\($0)" } ?? "–")
                Self.stopButton
            }
        }
    }

    /// Counts up from the reference start while running; frozen while paused.
    @ViewBuilder
    static func clock(_ state: NOOPActivityAttributes.ContentState) -> some View {
        if let start = state.workoutTimerStart {
            Text(timerInterval: start...Date.distantFuture, countsDown: false)
        } else {
            Text(ActiveWorkoutClockText.format(state.workoutPausedSeconds ?? 0))
        }
    }

    static var stopButton: some View {
        Button(intent: StopWorkoutIntent()) {
            Label("Stop", systemImage: "stop.fill")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 6)
        }
        .buttonStyle(.borderedProminent)
        .tint(StrandPalette.statusCritical)
        .accessibilityHint(Text("Ends and saves the workout"))
    }

    static func zoneTint(_ zone: Int?) -> Color {
        guard let zone, zone >= 1 else { return StrandPalette.effortColor }
        return StrandPalette.hrZoneColor(zone)
    }

    static func zoneText(_ zone: Int?) -> String {
        guard let zone else { return "" }
        return zone >= 1 ? String(localized: "Zone \(zone)") : String(localized: "Below Zone 1")
    }
}

/// `h:mm:ss` / `m:ss` for the frozen (paused) clock, matching how the running timer text reads.
private enum ActiveWorkoutClockText {
    static func format(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
}

/// Lock-Screen banner stat column (label over value). File-scope because the `ActivityConfiguration`
/// content closure isn't a method of `NOOPLiveActivity`.
///
/// #759 - the label and value are CENTRE-aligned so each value sits directly under its own label. The
/// old `.trailing` alignment right-pinned both to the column's edge: when the value was narrower than
/// the label (e.g. "12" under "Effort") it drifted to the label's right edge instead of under it, which
/// read as "the number doesn't line up with its label". `fixedSize` stops either line truncating so the
/// pairing is never clipped at narrow widths.
@ViewBuilder
private func bannerStat(label: String, value: String) -> some View {
    VStack(alignment: .center, spacing: 2) {
        Text(label).font(.caption2).foregroundStyle(StrandPalette.textSecondary)
        Text(value).font(.headline).foregroundStyle(StrandPalette.textPrimary)
    }
    .multilineTextAlignment(.center)
    .fixedSize()
}

/// Dynamic Island expanded-region stat column (label over value). File-scope for the same reason as
/// `bannerStat`. #759 - centre-aligned + `fixedSize` for the same value-under-its-label fix as the banner.
@ViewBuilder
private func statColumn(label: String, value: String) -> some View {
    VStack(alignment: .center, spacing: 1) {
        Text(label).font(.caption2).foregroundStyle(.secondary)
        Text(value).font(.headline)
    }
    .multilineTextAlignment(.center)
    .fixedSize()
}
