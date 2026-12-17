import Foundation

/// Pure date math: when does an alarm go off next, and is it due right now?
///
/// An alarm is due when its moment has *passed* and nobody handled it yet, rather than when the clock
/// happens to read the same minute. That is what lets alarms survive sleep, a busy main thread and
/// two alarms set for the same time.
public enum AlarmSchedule {
    /// How late an alarm may still ring, e.g. when the Mac wakes up after the scheduled time.
    public static let lateTolerance: TimeInterval = 30 * 60
    
    /// Next moment the alarm will go off, strictly after `now`.
    public static func nextDate(for alarm: AlarmItem, after now: Date, calendar: Calendar = .current) -> Date? {
        guard alarm.isEnabled else { return nil }
        if alarm.isSnoozed, let until = alarm.snoozeUntil {
            return until > now ? until : nil
        }
        if let fireDate = alarm.fireDate {
            return fireDate > now ? fireDate : nil
        }
        return (0...7).lazy
            .compactMap { occurrence(of: alarm, dayOffset: $0, from: now, calendar: calendar) }
            .first { $0 > now }
    }
    
    /// The moment the alarm should already be ringing for, or `nil` if it isn't due.
    /// - Parameter busySince: when another alarm started ringing; waiting for it doesn't count as late.
    public static func dueDate(
        for alarm: AlarmItem, at now: Date, busySince: Date? = nil, calendar: Calendar = .current
    ) -> Date? {
        guard alarm.isEnabled else { return nil }
        let oldest = min(now, busySince ?? now).addingTimeInterval(-lateTolerance)
        
        if alarm.isSnoozed, let until = alarm.snoozeUntil {
            return (oldest...now).contains(until) ? until : nil
        }
        if let fireDate = alarm.fireDate {
            let alreadyRang = alarm.lastTriggeredDate.map { $0 >= fireDate } ?? false
            return !alreadyRang && (oldest...now).contains(fireDate) ? fireDate : nil
        }
        
        // Setting, editing or enabling an alarm after its time means "from the next one on".
        let handledUntil = max(alarm.lastTriggeredDate ?? .distantPast, alarm.safeUpdatedAt)
        return [0, -1].lazy
            .compactMap { occurrence(of: alarm, dayOffset: $0, from: now, calendar: calendar) }
            .first { (oldest...now).contains($0) && $0 > handledUntil }
    }
    
    /// For a snooze or timer that went by so long ago that ringing makes no sense anymore: the
    /// moment it should have rung.
    public static func expiry(of alarm: AlarmItem, at now: Date, busySince: Date? = nil) -> Date? {
        guard alarm.isEnabled else { return nil }
        let oldest = min(now, busySince ?? now).addingTimeInterval(-lateTolerance)
        let moment = alarm.isSnoozed ? (alarm.snoozeUntil ?? .distantPast) : alarm.fireDate
        return moment.flatMap { $0 < oldest ? $0 : nil }
    }
    
    private static func occurrence(of alarm: AlarmItem, dayOffset: Int, from now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now)
        guard let day = calendar.date(byAdding: .day, value: dayOffset, to: today) else { return nil }
        if !alarm.repeatDays.isEmpty, !alarm.repeatDays.contains(calendar.component(.weekday, from: day)) {
            return nil
        }
        // `.nextTime` moves times skipped by daylight saving to the first valid moment.
        return calendar.nextDate(
            after: day.addingTimeInterval(-1),
            matching: DateComponents(hour: alarm.hour, minute: alarm.minute, second: 0),
            matchingPolicy: .nextTime
        )
    }
}
