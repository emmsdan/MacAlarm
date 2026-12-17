import Foundation
import Testing
@testable import Alarm

@MainActor
@Suite("Edge cases between devices and back-to-back alarms")
struct RegressionTests {
    private func decode(_ json: String) throws -> AlarmItem {
        try JSONDecoder().decode(AlarmItem.self, from: Data(json.utf8))
    }

    @Test func firstLaunchShortlyAfterAStarterAlarmStaysQuiet() {
        let presenter = FakePresenter()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AlarmStore(storageDirectory: directory, presenter: presenter, clock: { date(2, 7, 45) })
        store.checkAlarms()
        #expect(presenter.started.isEmpty)
        #expect(store.nextUpcomingAlarm?.triggerDate == date(3, 7, 30))
    }

    @Test func wakingWithAStaleSnoozeKeepsNewerEditsFromElsewhere() {
        let a = Bench(at: date(2, 7, 0)), b = Bench(at: date(2, 7, 0))
        a.store.addAlarm(AlarmItem(title: "W", hour: 7, minute: 30, repeatDays: [2, 3]))
        a.advance(to: date(2, 7, 30))
        a.store.snoozeCurrentlyRinging()
        b.store.mergeRemoteAlarms(a.store.alarms)
        a.advance(to: date(2, 7, 39))
        a.store.dismissCurrentlyRinging()
        a.now = date(2, 22, 0)
        var edited = a.store.alarms[0]
        edited.hour = 5
        a.store.saveEdits(edited)

        b.advance(to: date(3, 4, 0))
        b.store.mergeRemoteAlarms(a.store.alarms)
        a.store.mergeRemoteAlarms(b.store.alarms)
        #expect(a.store.alarms[0].hour == 5)
        #expect(b.store.alarms[0].hour == 5)
    }

    @Test func wakingLateDoesNotDeleteATimerSnoozedElsewhere() {
        let a = Bench(at: date(2, 10, 0)), b = Bench(at: date(2, 10, 0))
        a.store.addTimer(title: "T", description: "", minutes: 5)
        b.store.mergeRemoteAlarms(a.store.alarms)
        a.advance(to: date(2, 10, 5))
        a.now = date(2, 10, 33)
        a.store.snoozeCurrentlyRinging()
        b.advance(to: date(2, 10, 36))
        a.store.mergeRemoteAlarms(b.store.alarms, deletedIds: b.store.deletedAlarmIds)
        a.advance(to: date(2, 10, 38))
        #expect(a.presenter.started == ["T", "T"])
    }

    @Test func olderVersionsDoNotResetNewSettings() throws {
        let bench = Bench(at: date(2, 7, 0))
        bench.store.addAlarm(AlarmItem(
            title: "A", hour: 7, minute: 30, challengeType: .mathChallenge,
            mathProblemCount: 3, mathDifficulty: .hard, snoozeEnabled: false
        ))
        let id = bench.store.alarms[0].id
        let sent = date(2, 7, 1).timeIntervalSinceReferenceDate
        bench.store.applyRemote([try decode(
            #"{"id":"\#(id)","title":"Renamed","hour":7,"minute":30,"challengeType":"math_challenge","updatedAt":\#(sent)}"#
        )])
        let alarm = bench.store.alarms[0]
        #expect(alarm.title == "Renamed")
        #expect((alarm.mathProblemCount, alarm.mathDifficulty, alarm.snoozeEnabled) == (3, .hard, false))
    }

    @Test func savingAnOpenEditorKeepsTheSnooze() {
        let bench = Bench(at: date(2, 7, 0))
        bench.store.addAlarm(AlarmItem(title: "W", hour: 7, minute: 30, repeatDays: [2]))
        let draft = bench.store.alarms[0]
        bench.advance(to: date(2, 7, 30))
        bench.store.snoozeCurrentlyRinging()
        bench.now = date(2, 7, 31)
        bench.store.saveEdits(draft)
        bench.advance(to: date(2, 7, 39))
        #expect(bench.presenter.started.count == 2)

        // And the other way round: a snooze that is over doesn't come back.
        var snoozedDraft = draft
        snoozedDraft.isSnoozed = true
        snoozedDraft.snoozeUntil = date(2, 7, 39)
        bench.store.dismissCurrentlyRinging()
        bench.now = date(2, 7, 40)
        bench.store.saveEdits(snoozedDraft)
        #expect(bench.presenter.started.count == 2)
    }

    @Test func alarmsWaitTheirTurnHoweverLongTheFirstOneRings() {
        let bench = Bench(at: date(2, 7, 0))
        bench.store.addAlarm(AlarmItem(title: "A", hour: 7, minute: 30))
        bench.store.addTimer(title: "Pills", description: "", minutes: 31)
        bench.store.addAlarm(AlarmItem(title: "C", hour: 7, minute: 35))
        bench.advance(to: date(2, 7, 30))
        bench.now = date(2, 8, 20)
        bench.store.dismissCurrentlyRinging()
        bench.now = date(2, 9, 10)
        bench.store.dismissCurrentlyRinging()
        #expect(bench.presenter.started == ["A", "Pills", "C"])
    }

    @Test func absurdRemoteValuesDoNotCrash() throws {
        let bench = Bench(at: Date())
        bench.store.applyRemote([try decode(#"{"fireDate":1e300}"#)])
        let next = try #require(bench.store.nextUpcomingAlarm?.triggerDate)
        #expect(Countdown.text(until: next).hasPrefix("in "))
        #expect(Countdown.text(until: Date(timeIntervalSinceReferenceDate: 1e300)).hasPrefix("in "))

        let justNow = Date().timeIntervalSinceReferenceDate - 5
        bench.store.applyRemote([try decode(#"{"isSnoozed":true,"snoozeUntil":\#(justNow),"snoozeCount":9223372036854775807}"#)])
        bench.store.snoozeCurrentlyRinging()
        #expect(bench.store.alarms.contains { $0.snoozeCount == 1001 })
    }

    @Test func turningAnAlarmOffDuringASnoozeSticks() {
        let a = Bench(at: date(2, 7, 0)), b = Bench(at: date(2, 7, 0))
        a.store.addAlarm(AlarmItem(title: "W", hour: 7, minute: 30, repeatDays: [2, 3]))
        a.advance(to: date(2, 7, 30))
        a.store.snoozeCurrentlyRinging()
        b.store.mergeRemoteAlarms(a.store.alarms)
        a.now = date(2, 7, 33)
        a.store.toggleAlarm(id: a.store.alarms[0].id)
        b.advance(to: date(2, 20, 0))
        a.store.mergeRemoteAlarms(b.store.alarms)
        #expect(!a.store.alarms[0].isEnabled)
    }

    @Test func alarmsMissedWithTheLidClosedOnARingingOneStayQuiet() {
        let bench = Bench(at: date(2, 7, 0))
        for hour in [7, 9, 13] {
            bench.store.addAlarm(AlarmItem(title: "\(hour)h", hour: hour, minute: 30, repeatDays: [2]))
        }
        bench.advance(to: date(2, 7, 30))
        bench.store.macWillSleep()
        bench.now = date(2, 20, 0)
        bench.store.macDidWake()
        bench.store.dismissCurrentlyRinging()
        #expect(bench.presenter.started == ["7h"])
    }

    @Test func aShortSleepDoesNotDropAnAlarmWaitingItsTurn() {
        let bench = Bench(at: date(2, 7, 0))
        bench.store.addAlarm(AlarmItem(title: "A", hour: 7, minute: 30))
        bench.store.addTimer(title: "Pills", description: "", minutes: 35)
        bench.advance(to: date(2, 7, 30))
        bench.now = date(2, 8, 10)
        bench.store.macWillSleep()
        bench.now = date(2, 8, 11)
        bench.store.macDidWake()
        bench.store.dismissCurrentlyRinging()
        #expect(bench.presenter.started == ["A", "Pills"])
    }

    @Test func savingADeletedAlarmDoesNotReviveItsSnooze() {
        let bench = Bench(at: date(2, 7, 0))
        bench.store.addAlarm(AlarmItem(title: "W", hour: 7, minute: 30, repeatDays: [2]))
        bench.advance(to: date(2, 7, 30))
        bench.store.snoozeCurrentlyRinging()
        let draft = bench.store.alarms[0]
        bench.store.deleteAlarm(id: draft.id)
        bench.now = date(2, 7, 50)
        bench.store.saveEdits(draft)
        #expect(bench.presenter.started == ["W"])
        #expect(bench.store.alarms.count == 1)
    }

    @Test func ringingJustBeforeTheWakeNoticeKeepsTheQueue() {
        let bench = Bench(at: date(1, 23, 0))
        for minute in [30, 45] {
            bench.store.addAlarm(AlarmItem(title: "\(minute)", hour: 7, minute: minute))
        }
        bench.store.macWillSleep()
        bench.advance(to: date(2, 7, 40))
        bench.now = date(2, 7, 40, 1)
        bench.store.macDidWake()
        bench.now = date(2, 8, 20)
        bench.store.dismissCurrentlyRinging()
        #expect(bench.presenter.started == ["30", "45"])
    }
}
