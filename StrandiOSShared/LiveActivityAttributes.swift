#if os(iOS)
import Foundation
import ActivityKit

/// Live Activity attributes for an active live-HR / workout session. Shared between the app (which
/// starts/updates the activity) and the widget extension (which renders it on the Lock Screen and in
/// the Dynamic Island).
public struct NOOPActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var bpm: Int?
        public var recovery: Int?
        public var bonded: Bool
        // Effort / strain on NOOP's 0–100 axis (#446) — one more stat in the Dynamic Island expanded
        // region. OPTIONAL with a nil default so an activity started by an older build still decodes.
        public var effort: Int?

        // Workout mode: set while a manual workout runs, so the banner turns into a workout readout with a
        // Stop button (people forgot to end a session and it ran on for hours). All OPTIONAL with nil
        // defaults, so an activity started by an older build still decodes; nil `workoutSport` = no workout.
        /// The sport the workout was started as. Non-nil exactly while a workout is running.
        public var workoutSport: String?
        /// Running: the clock's reference start (the real start pushed forward by the time spent paused), so
        /// the widget's own timer counts the active time without NOOP pushing every second. Nil while paused.
        public var workoutTimerStart: Date?
        /// Paused: the active time so far, shown frozen. Nil while running.
        public var workoutPausedSeconds: Int?
        /// HR zone 1–5 for the current heart rate (0 = below zone 1), nil with no heart rate.
        public var workoutZone: Int?
        /// Estimated active calories so far.
        public var workoutKcal: Int?

        public init(bpm: Int?, recovery: Int?, bonded: Bool, effort: Int? = nil,
                    workoutSport: String? = nil, workoutTimerStart: Date? = nil,
                    workoutPausedSeconds: Int? = nil, workoutZone: Int? = nil, workoutKcal: Int? = nil) {
            self.bpm = bpm
            self.recovery = recovery
            self.bonded = bonded
            self.effort = effort
            self.workoutSport = workoutSport
            self.workoutTimerStart = workoutTimerStart
            self.workoutPausedSeconds = workoutPausedSeconds
            self.workoutZone = workoutZone
            self.workoutKcal = workoutKcal
        }

        public var isWorkout: Bool { workoutSport != nil }
    }

    /// Static title shown for the session.
    public var title: String

    public init(title: String = "Live HR") {
        self.title = title
    }
}
#endif
