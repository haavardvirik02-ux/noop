import Foundation

// AlcoholRecovery.swift — how hard did a logged drinking night hit, and how many nights did it take to get
// back to normal? Pure, deterministic, DB-free.
//
// BehaviorInsights / DoseResponseEngine already answer "on drinking days, is Charge lower on average?".
// This answers the per-episode question those averages cannot: after THIS night out, how far did HRV
// and resting HR move from the user's own baseline, and how many nights until both were back inside
// their normal range. Over several episodes that gives a personal "you usually need N nights" figure.
//
// Evidence: alcohol acutely raises nocturnal heart rate and lowers HRV, dose-dependently (Pietilä et al.
// 2018, JMIR Mental Health 5(1):e23 — first 3 h of sleep, low/moderate/high intake: HR +1.4/+4.0/+8.7
// bpm, RMSSD −2.0/−5.7/−12.9 ms). No published model gives a population recovery time, so this engine
// does not predict one: it MEASURES each user's own recovery against their own baseline.
//
// Alignment: a drink logged on journal day D affects the night that ends on wake-day D+1 — the same L=1
// pairing EffectRanker / DoseResponseEngine use (CorrelationEngine.shiftDay).
//
// WELLNESS ONLY — an observation about the user's own numbers, not medical advice.
//
// Kotlin twin: android/app/src/main/java/com/noop/analytics/AlcoholRecovery.kt (pinned by test).
public enum AlcoholRecovery {

    // MARK: - Tuning constants (pinned by test; mirror the Kotlin twin exactly)

    /// Nights after the drinking night that are followed before calling it "not back within the window".
    public static let maxFollowNights = 4
    /// Baseline window: the nights ending on the drinking day itself (its pre-drink sleep).
    public static let baselineNights = 28
    /// Nights after any drinking day kept out of every baseline. Two, not `maxFollowNights`: alcohol's
    /// measurable effect is concentrated in the next night or two, and excluding more starves the
    /// baseline of anyone who drinks a few times a week.
    public static let baselineExcludeNights = 2
    /// Nights a metric's baseline needs before that metric is used at all.
    public static let minBaselineNights = 7
    /// A night is "back to normal" when HRV is no more than this many SDs below its baseline mean and
    /// resting HR no more than this many SDs above it — the user's own ~normal night-to-night range.
    public static let normalBandSD = 1.0
    /// SD floors so an unusually steady baseline can't make a tiny wobble read as a hit.
    public static let hrvSDFloor = 2.0
    public static let rhrSDFloor = 1.0
    /// Recovered episodes needed before a typical recovery time or average hit is reported.
    public static let minEpisodesForSummary = 3

    /// One night's numbers. `day` is the wake-day key "yyyy-MM-dd".
    public struct Night: Equatable, Sendable {
        public let day: String
        public let hrv: Double?
        public let restingHR: Double?
        public init(day: String, hrv: Double?, restingHR: Double?) {
            self.day = day; self.hrv = hrv; self.restingHR = restingHR
        }
    }

    public enum Outcome: String, Equatable, Sendable, Codable {
        /// Back inside the normal range after `nightsToRecover` nights (0 = no measurable hit).
        case recovered
        /// The data ends before recovery — this is the "you're still recovering" state.
        case stillRecovering
        /// Not back to normal within `maxFollowNights`.
        case notWithinWindow
        /// Another drinking night started before recovery, so this episode's recovery can't be isolated.
        case interrupted
        /// Too little clean baseline (or no data the morning after) to judge this episode.
        case insufficientData
    }

    public struct Episode: Equatable, Sendable {
        /// Journal day the drink was logged on.
        public let drinkDay: String
        /// Wake-day of the night after drinking (`drinkDay` + 1).
        public let impactDay: String
        /// HRV on the impact night vs baseline mean, in percent (negative = lower). nil without data.
        public let hrvChangePct: Double?
        /// Resting HR on the impact night minus baseline mean, in bpm. nil without data.
        public let restingHRChange: Double?
        /// Nights until back to normal (only for `.recovered`).
        public let nightsToRecover: Int?
        public let outcome: Outcome
    }

    public struct Result: Equatable, Sendable {
        /// Every judged episode, newest first.
        public let episodes: [Episode]
        /// Median nights to recover across recovered episodes; nil below `minEpisodesForSummary`.
        public let typicalNightsToRecover: Double?
        /// Mean impact-night HRV change (%) across episodes with a value; nil below the minimum.
        public let averageHRVChangePct: Double?
        /// Mean impact-night resting-HR change (bpm) across episodes with a value; nil below the minimum.
        public let averageRestingHRChange: Double?
        /// The newest episode when it is still in progress (the "still recovering" banner), else nil.
        public let current: Episode?
    }

    /// True when a journal question is about alcohol. "alcohol" only: "drink" alone would also catch
    /// water / caffeine questions. Matches "Any alcohol?", WHOOP's alcoholic-drinks question and the
    /// numeric alcohol log.
    public static func isAlcoholQuestion(_ question: String) -> Bool {
        question.lowercased().contains("alcohol")
    }

    // MARK: - Evaluate

    /// `nights` oldest → newest (gaps allowed); `drinkDays` the journal days alcohol was logged "yes".
    public static func evaluate(nights: [Night], drinkDays: Set<String>) -> Result {
        var byDay: [String: Night] = [:]
        for n in nights { byDay[n.day] = n }
        let lastDay = nights.last?.day

        // Nights alcohol most likely moved: the baselineExcludeNights nights after every drinking day. They
        // never enter a baseline, so one big weekend can't drag "normal" toward itself.
        let affected = excludedNights(drinkDays)

        var episodes: [Episode] = []
        for drinkDay in drinkDays.sorted() {
            guard let impactDay = CorrelationEngine.shiftDay(drinkDay, by: 1) else { continue }
            // A drink logged after the data ends has no night to judge yet.
            if let lastDay, impactDay > lastDay { continue }

            var hrvBase: [Double] = []
            var rhrBase: [Double] = []
            for k in 0..<baselineNights {
                guard let day = CorrelationEngine.shiftDay(drinkDay, by: -k),
                      !affected.contains(day), let n = byDay[day] else { continue }
                if let v = n.hrv { hrvBase.append(v) }
                if let v = n.restingHR { rhrBase.append(v) }
            }
            let hrvStats = hrvBase.count >= minBaselineNights ? stats(hrvBase, floor: hrvSDFloor) : nil
            let rhrStats = rhrBase.count >= minBaselineNights ? stats(rhrBase, floor: rhrSDFloor) : nil

            let impact = byDay[impactDay]
            let hrvChange: Double? = {
                guard let s = hrvStats, let v = impact?.hrv, s.mean > 0 else { return nil }
                return (v - s.mean) / s.mean * 100.0
            }()
            let rhrChange: Double? = {
                guard let s = rhrStats, let v = impact?.restingHR else { return nil }
                return v - s.mean
            }()
            guard hrvChange != nil || rhrChange != nil else {
                episodes.append(Episode(drinkDay: drinkDay, impactDay: impactDay, hrvChangePct: nil,
                                        restingHRChange: nil, nightsToRecover: nil, outcome: .insufficientData))
                continue
            }

            // Walk the nights after drinking until one is back inside the normal band on every metric
            // that has a baseline. A missing night is skipped (unknown), not counted as recovered.
            var outcome = Outcome.notWithinWindow
            var nightsToRecover: Int? = nil
            for k in 1...maxFollowNights {
                guard let day = CorrelationEngine.shiftDay(drinkDay, by: k) else { break }
                if let lastDay, day > lastDay { outcome = .stillRecovering; break }
                if k > 1, let prev = CorrelationEngine.shiftDay(drinkDay, by: k - 1), drinkDays.contains(prev) {
                    outcome = .interrupted; break
                }
                guard let n = byDay[day] else { continue }
                if isNormal(n, hrv: hrvStats, rhr: rhrStats) {
                    outcome = .recovered
                    nightsToRecover = k - 1
                    break
                }
            }
            episodes.append(Episode(drinkDay: drinkDay, impactDay: impactDay, hrvChangePct: hrvChange,
                                    restingHRChange: rhrChange, nightsToRecover: nightsToRecover,
                                    outcome: outcome))
        }

        let judged = episodes.filter { $0.outcome != .insufficientData }
        let recoveredNights = judged.compactMap { $0.outcome == .recovered ? $0.nightsToRecover : nil }
        let hrvChanges = judged.compactMap(\.hrvChangePct)
        let rhrChanges = judged.compactMap(\.restingHRChange)
        let newestFirst = Array(judged.reversed())
        return Result(
            episodes: newestFirst,
            typicalNightsToRecover: recoveredNights.count >= minEpisodesForSummary ? median(recoveredNights) : nil,
            averageHRVChangePct: hrvChanges.count >= minEpisodesForSummary ? mean(hrvChanges) : nil,
            averageRestingHRChange: rhrChanges.count >= minEpisodesForSummary ? mean(rhrChanges) : nil,
            current: newestFirst.first.flatMap { $0.outcome == .stillRecovering ? $0 : nil })
    }

    // MARK: - Helpers

    /// The nights kept out of every baseline: the `baselineExcludeNights` after each drinking day.
    static func excludedNights(_ drinkDays: Set<String>) -> Set<String> {
        var out = Set<String>()
        for d in drinkDays {
            for k in 1...baselineExcludeNights {
                if let day = CorrelationEngine.shiftDay(d, by: k) { out.insert(day) }
            }
        }
        return out
    }

    struct Stats: Equatable { let mean: Double; let sd: Double }

    static func stats(_ xs: [Double], floor: Double) -> Stats {
        let m = mean(xs)
        var sumSq = 0.0
        for x in xs { sumSq += (x - m) * (x - m) }
        let sd = xs.count > 1 ? (sumSq / Double(xs.count - 1)).squareRoot() : 0
        return Stats(mean: m, sd: max(sd, floor))
    }

    /// Back inside the normal band on every metric that has both a baseline and a reading this night.
    /// A night with no usable reading at all is not "normal".
    static func isNormal(_ n: Night, hrv: Stats?, rhr: Stats?) -> Bool {
        var checked = false
        if let s = hrv, let v = n.hrv {
            checked = true
            if v < s.mean - normalBandSD * s.sd { return false }
        }
        if let s = rhr, let v = n.restingHR {
            checked = true
            if v > s.mean + normalBandSD * s.sd { return false }
        }
        return checked
    }

    static func mean(_ xs: [Double]) -> Double {
        var sum = 0.0
        for x in xs { sum += x }
        return sum / Double(xs.count)
    }

    static func median(_ xs: [Int]) -> Double {
        let s = xs.sorted()
        let mid = s.count / 2
        return s.count % 2 == 1 ? Double(s[mid]) : Double(s[mid - 1] + s[mid]) / 2.0
    }
}
