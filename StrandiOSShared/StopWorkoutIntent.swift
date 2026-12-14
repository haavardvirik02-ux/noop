#if os(iOS)
import Foundation
import AppIntents

/// The Stop button on the workout Lock Screen banner. Built into both the app and the widget extension (the
/// widget needs the type to draw `Button(intent:)`), but as a `LiveActivityIntent` iOS runs `perform` in the
/// APP's process, launching it in the background if need be, where `StopWorkoutIntent.handler` is set at launch.
/// Ends and SAVES the workout, the same as End in the app.
struct StopWorkoutIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Stop Workout"
    static var description = IntentDescription("End and save the workout running in NOOP.")
    static var openAppWhenRun = false
    /// Not offered in Shortcuts or Spotlight: it is the banner's button.
    static var isDiscoverable = false

    /// Set by the app at launch (`StrandiOSApp.init`). Nil in the widget extension, which never runs `perform`.
    @MainActor static var handler: (() -> Void)?

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        Self.handler?()
        return .result()
    }
}
#endif
