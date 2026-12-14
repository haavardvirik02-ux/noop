import Foundation
import UserNotifications

/// Surfaces the illness early-warning as a macOS user notification when the banner transitions
/// from clear to raised — today it is silent unless the window is open (the menu-bar extra keeps
/// NOOP alive). Rate-limited to once per local calendar day; the in-app banner stays the live
/// surface. On-device only; the summary is APPROXIMATE — informational, not a diagnosis.
enum IllnessNotifier {
    private static let lastDayKey = "behavior.illnessLastNotifiedDay"

    /// Ask up front (called when the user enables the watch) so the system dialog appears at a
    /// predictable moment, not on the first 3 a.m. transition.
    static func requestAuthorization() {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Post the early-warning, at most once per local calendar day.
    static func post(_ message: String) {
        let day = dayKey(Date())
        let d = UserDefaults.standard
        guard d.string(forKey: lastDayKey) != day else { return }
        // Mark the day up front so the once-per-day limit holds even if the user declined
        // notifications or delivery is deferred — the in-app banner stays the live surface either
        // way, and we never re-prompt or retry on every transition.
        d.set(day, forKey: lastDayKey)
        let center = UNUserNotificationCenter.current()
        // Authorization is requested once via requestAuthorization() when the watch is enabled;
        // here we only check status (no second system prompt).
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Early warning: take it easy")
            content.subtitle = String(localized: "On-device estimate (approximate), not a diagnosis.")
            content.body = message
            content.sound = .default
            center.add(UNNotificationRequest(identifier: "illness-watch",
                                             content: content, trigger: nil))
        }
    }

    private static let lastEarlyDayKey = "behavior.illnessLastEarlyNotifiedDay"
    private static let wasMildKey = "behavior.illnessWasMild"

    /// Pure gate for the early nudge (twin of Android `IllnessAlertPolicy.shouldNotifyEarly`): only on a
    /// genuine transition into the mild level, at most once per day, and never on a day the raised
    /// alert already went out. The previous state is PERSISTED, so a relaunch is not a transition.
    static func shouldNotifyEarly(mild: Bool, enabled: Bool, previouslyMild: Bool?,
                                  lastEarlyDay: String?, lastRaisedDay: String?, today: String) -> Bool {
        enabled && mild && previouslyMild == false && lastEarlyDay != today && lastRaisedDay != today
    }

    /// Gentle early nudge for the engine's "mild" level (score in the elevated band, two or more signals
    /// up, nothing logged that explains it), so there is time to ease off before it climbs. Call on
    /// every evaluation, including with the watch off, so the persisted edge records every change.
    /// Tracked under its own day key so an early nudge cannot swallow a raised alert later that day.
    static func onEarlyEvaluated(mild: Bool, enabled: Bool, message: String) {
        let day = dayKey(Date())
        let d = UserDefaults.standard
        let previouslyMild = d.object(forKey: wasMildKey) as? Bool
        let notify = shouldNotifyEarly(mild: mild, enabled: enabled, previouslyMild: previouslyMild,
                                       lastEarlyDay: d.string(forKey: lastEarlyDayKey),
                                       lastRaisedDay: d.string(forKey: lastDayKey), today: day)
        if previouslyMild != mild { d.set(mild, forKey: wasMildKey) }
        guard notify else { return }
        d.set(day, forKey: lastEarlyDayKey)
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "Signals are creeping up")
            content.subtitle = String(localized: "On-device estimate (approximate), not a diagnosis.")
            content.body = message
            content.sound = .default
            center.add(UNNotificationRequest(identifier: "illness-watch-early",
                                             content: content, trigger: nil))
        }
    }

    private static func dayKey(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}
