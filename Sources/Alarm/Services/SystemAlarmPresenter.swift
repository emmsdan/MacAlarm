import Foundation

/// The real thing: takes over the screen, plays the alarm and keeps the display on.
@MainActor
final class SystemAlarmPresenter: AlarmPresenting {
    private let screen = FullScreenAlarmManager()
    private let displaySleep = SleepAssertion(.display)
    
    func start(_ alarm: AlarmItem) {
        SleepAssertion.wakeDisplay()
        displaySleep.hold(reason: "Alarm: \(alarm.title)")
        screen.show(alarm)
        AudioEngine.shared.startRinging(for: alarm)
    }
    
    func stop() {
        AudioEngine.shared.stopRinging()
        screen.dismiss()
        displaySleep.release()
    }
}
