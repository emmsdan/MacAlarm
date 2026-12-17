import Foundation
import Testing
@testable import Alarm

@MainActor
@Suite("When alarms ring")
struct SchedulingTests {
    private func alarm(_ title: String, _ hour: Int, _ minute: Int, days: [Int] = [], snooze: Bool = true) -> AlarmItem {
        AlarmItem(title: title, hour: hour, minute: minute, repeatDays: days, snoozeEnabled: snooze)
    }
    
    @Test func ringsOnceAtItsTime() {
        let bench = Bench(at: date(2, 7, 0))
        bench.store.addAlarm(alarm("A", 7, 30))
        bench.advance(to: date(2, 7, 29, 59))
        #expect(bench.presenter.started.isEmpty)
        bench.advance(to: date(2, 7, 30))
        #expect(bench.presenter.started == ["A"])
        bench.store.dismissCurrentlyRinging()
        bench.advance(to: date(2, 7, 30, 30))
        #expect(bench.presenter.started == ["A"])
        #expect(bench.store.alarms.first?.isEnabled == false)
    }
    
    @Test func ringsLateWhenTheMacWasAsleepAtThatMinute() {
        let bench = Bench(at: date(2, 7, 0))
        bench.store.addAlarm(alarm("A", 7, 30, days: [2]))
        bench.advance(to: date(2, 7, 41))
        #expect(bench.presenter.started == ["A"])
    }
    
    @Test func staysQuietWhenFarTooLate() {
        let bench = Bench(at: date(2, 7, 0))
        bench.store.addAlarm(alarm("A", 7, 30, days: [2]))
        bench.advance(to: date(2, 9, 0))
        #expect(bench.presenter.started.isEmpty)
        #expect(bench.store.nextUpcomingAlarm?.triggerDate == date(9, 7, 30))
    }
    
    @Test func lateJustAfterMidnight() {
        let bench = Bench(at: date(2, 23, 0))
        bench.store.addAlarm(alarm("A", 23, 55, days: [2]))
        bench.advance(to: date(3, 0, 5))
        #expect(bench.presenter.started == ["A"])
    }
    
    @Test func twoAlarmsAtTheSameTimeBothRing() {
        let bench = Bench(at: date(2, 7, 0))
        bench.store.addAlarm(alarm("A", 7, 30))
        bench.store.addAlarm(alarm("B", 7, 30))
        bench.advance(to: date(2, 7, 30))
        // The first is only dealt with minutes later.
        bench.now = date(2, 7, 34)
        bench.store.dismissCurrentlyRinging()
        #expect(Set(bench.presenter.started) == ["A", "B"])
        #expect(bench.store.currentlyRingingAlarm != nil)
    }
    
    @Test func settingAnAlarmForAMinuteThatStartedWaitsForTheNextDay() {
        let bench = Bench(at: date(2, 7, 30, 20))
        bench.store.addAlarm(alarm("A", 7, 30))
        #expect(bench.presenter.started.isEmpty)
        #expect(bench.store.nextUpcomingAlarm?.triggerDate == date(3, 7, 30))
    }
    
    @Test func skipsDaysThatAreNotSelected() {
        let bench = Bench(at: date(6, 8, 0)) // Friday
        bench.store.addAlarm(alarm("A", 7, 30, days: [2, 3, 4, 5, 6]))
        #expect(bench.store.nextUpcomingAlarm?.triggerDate == date(9, 7, 30))
        bench.advance(to: date(7, 7, 30))
        #expect(bench.presenter.started.isEmpty)
    }
    
    @Test func timerGoesOffExactlyAndThenDisappears() {
        let bench = Bench(at: date(2, 10, 0, 50))
        bench.store.addTimer(title: "T", description: "", minutes: 5)
        bench.advance(to: date(2, 10, 5, 0))
        #expect(bench.presenter.started.isEmpty)
        bench.advance(to: date(2, 10, 5, 50))
        #expect(bench.presenter.started == ["T"])
        bench.store.dismissCurrentlyRinging()
        #expect(bench.store.alarms.isEmpty)
    }
    
    @Test func snoozeRingsAgainAndCounts() {
        let bench = Bench(at: date(2, 7, 0))
        bench.store.addAlarm(alarm("A", 7, 30, days: [2]))
        bench.advance(to: date(2, 7, 30))
        bench.store.snoozeCurrentlyRinging()
        #expect(bench.store.currentlyRingingAlarm == nil)
        bench.advance(to: date(2, 7, 38, 59))
        #expect(bench.presenter.started.count == 1)
        bench.advance(to: date(2, 7, 39))
        #expect(bench.presenter.started.count == 2)
        #expect(bench.store.currentlyRingingAlarm?.snoozeCount == 1)
    }
    
    @Test func snoozeCanBeTurnedOff() {
        let bench = Bench(at: date(2, 7, 0))
        bench.store.addAlarm(alarm("A", 7, 30, snooze: false))
        bench.advance(to: date(2, 7, 30))
        bench.store.snoozeCurrentlyRinging()
        #expect(bench.store.currentlyRingingAlarm != nil)
        #expect(bench.presenter.stops == 0)
    }
    
    @Test func dismissingOnAnotherDeviceSilencesOnlyThatAlarm() {
        let bench = Bench(at: date(2, 7, 0))
        bench.store.addAlarm(alarm("A", 7, 30, days: [2]))
        bench.store.addAlarm(alarm("B", 9, 0))
        bench.advance(to: date(2, 7, 30))
        
        var other = bench.store.alarms.first { $0.title == "B" }!
        other.updatedAt = date(2, 7, 31)
        bench.store.applyRemote([other])
        #expect(bench.store.currentlyRingingAlarm?.title == "A")
        
        var dismissed = bench.store.alarms.first { $0.title == "A" }!
        dismissed.updatedAt = date(2, 7, 32)
        bench.now = date(2, 7, 32)
        bench.store.applyRemote([dismissed])
        #expect(bench.store.currentlyRingingAlarm == nil)
        #expect(bench.presenter.started == ["A"])
    }
    
    @Test func corruptedTimesAreClampedInsteadOfCrashing() throws {
        let json = #"{"title":"X","hour":99,"minute":-5,"repeatDays":[9,2,2],"snoozeMinutes":0}"#
        let alarm = try JSONDecoder().decode(AlarmItem.self, from: Data(json.utf8))
        #expect((alarm.hour, alarm.minute) == (23, 0))
        #expect(alarm.repeatDays == [2])
        #expect(AlarmSchedule.nextDate(for: alarm, after: date(2, 0, 0)) == date(2, 23, 0))
    }
    
    @Test func timeSkippedByDaylightSavingStillRings() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let before = calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 0))!
        let next = AlarmSchedule.nextDate(for: alarm("A", 2, 30), after: before, calendar: calendar)
        #expect(next == calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 3)))
    }
    
    @Test func mathChallengeRestartsOnAWrongAnswer() {
        var challenge = MathChallenge(required: 3, difficulty: .hard)
        #expect(challenge.submit("") == .ignored)
        #expect(challenge.submit("\(challenge.problem.answer)") == .next)
        #expect(challenge.submit("\(challenge.problem.answer)") == .next)
        #expect(challenge.submit("-1") == .wrong)
        #expect(challenge.solved == 0)
        #expect(challenge.submit("\(challenge.problem.answer)") == .next)
        #expect(challenge.submit("\(challenge.problem.answer)") == .next)
        #expect(challenge.submit(" \(challenge.problem.answer) ") == .solved)
    }
    
    @Test func everyRoastTellsTheTime() {
        for template in AnnouncementTemplates.sarcasticOverdueTemplates {
            let text = AnnouncementTemplates.render(
                template: template, title: "T", description: "D", currentTime: "7:48 AM",
                scheduledTime: "7:30 AM", overdueMinutes: 18, snoozeCount: 2
            )
            #expect(text.contains("7:48 AM"))
            #expect(!text.contains("{"))
        }
    }
}
