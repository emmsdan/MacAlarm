import Foundation

/// Developer-configurable templates for live voice announcements.
///
/// You can freely add, remove, or edit strings in `sarcasticOverdueTemplates`.
/// The audio engine randomly picks one template from this list whenever an alarm
/// has been snoozed repeatedly or is 5+ minutes past its originally scheduled time.
///
/// Available placeholders:
/// - `{title}`: The alarm title (e.g. "Morning Workout")
/// - `{description}`: The alarm description (e.g. "Time to hit the gym")
/// - `{currentTime}`: The live clock time when spoken (e.g. "7:48 AM")
/// - `{scheduledTime}`: The original time the alarm was set for (e.g. "7:30 AM")
/// - `{overdueMinutes}`: Total minutes elapsed since the original scheduled time (e.g. "18")
/// - `{snoozeCount}`: Number of times the alarm has been snoozed (e.g. "2")
public enum AnnouncementTemplates {
    
    // MARK: - Sarcastic Overdue Templates (Easy to update/extend)
    
    /// Built-in templates, unless the app bundle ships a non-empty
    /// `sarcastic_overdue_templates.json` (an array of strings) to override them.
    public static let sarcasticOverdueTemplates: [String] = {
        guard let url = Bundle.main.url(forResource: "sarcastic_overdue_templates", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let custom = try? JSONDecoder().decode([String].self, from: data),
              !custom.isEmpty
        else { return builtInTemplates }
        return custom
    }()
    
    private static let builtInTemplates: [String] = [
        "Hmm, it is {currentTime}. Your \"{title}\", {description}, was scheduled for {scheduledTime}. You are {overdueMinutes} minutes late. Is this productivity or a comedy show?",
        "Your \"{title}\" is {overdueMinutes} minutes overdue. You have snoozed {snoozeCount} times. At this point, the snooze button deserves your job.",
        "Excuse me, human. Your \"{title}\" was scheduled for {scheduledTime}. It is now {currentTime}. Are we doing the task or just admiring the notification?",
        "Your \"{title}\" is still pending. {description}. You have snoozed {snoozeCount} times. Even your alarm is starting to feel ignored.",
        "It is {currentTime}. Your \"{title}\" is {overdueMinutes} minutes overdue. You have hit snooze {snoozeCount} times. Is this a task or a long-term relationship?",
        "Your \"{title}\" has been waiting since {scheduledTime}. It is now {currentTime}. {description}. Please stop treating your alarm like an optional suggestion.",
        "Breaking news: Your \"{title}\" is {overdueMinutes} minutes late. You have snoozed {snoozeCount} times. The pillow has officially won the election.",
        "Your \"{title}\" is overdue. {description}. You have snoozed {snoozeCount} times. At this point, you are not postponing a task, you are building a legacy.",
        "Hmm, {currentTime} already? Your \"{title}\" was scheduled for {scheduledTime}. You are {overdueMinutes} minutes behind. Is your clock broken or your ambition?",
        "Your \"{title}\" is still waiting. You have snoozed {snoozeCount} times. Your alarm is beginning to suspect this is personal.",
        "Your \"{title}\" is {overdueMinutes} minutes overdue. {description}. Your snooze count is {snoozeCount}. This is no longer a reminder. It is a documentary.",
        "Your \"{title}\" was scheduled for {scheduledTime}. It is now {currentTime}. You have snoozed {snoozeCount} times. Do you need a reminder or a legal representative?",
        "Your \"{title}\" is overdue by {overdueMinutes} minutes. You have snoozed {snoozeCount} times. Your commitment to avoiding commitment is remarkable.",
        "It is {currentTime}. Your \"{title}\" is still incomplete. {description}. You have snoozed {snoozeCount} times. Should I send the task a condolence message?",
        "Your \"{title}\" is overdue. You have snoozed {snoozeCount} times. Even your future self is tired of this conversation."
    ]
    
    // MARK: - Standard announcement
    
    /// Time as spoken by the announcement voice, which is always English.
    public static func spokenTime(for date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: Locale(identifier: "en_US")).hour().minute())
    }
    
    /// What the voice says on the given announcement of a ringing alarm (the first is cycle 1).
    public static func announcement(for alarm: AlarmItem, cycle: Int, at date: Date = Date()) -> String {
        let time = spokenTime(for: date)
        let title = alarm.title.isEmpty ? "Wake Up!" : alarm.title
        let description = alarm.description.isEmpty ? "It is time to rise and start your day!" : alarm.description
        let overdue = alarm.overdueMinutes(from: date)
        
        // Repeated snoozes get roasted straight away; merely being late is announced once first.
        if alarm.sarcasticSnoozeEnabled && (alarm.snoozeCount > 1 || (overdue >= 5 && cycle > 1)) {
            return randomSarcasticMessage(
                title: title,
                description: description,
                currentTime: time,
                scheduledTime: alarm.spokenTime,
                overdueMinutes: overdue,
                snoozeCount: alarm.snoozeCount
            )
        }
        
        if cycle == 1 {
            return "Alarm ringing! Time is \(time). \(title). \(description)."
        } else if cycle % 2 == 0 {
            return "Attention! Time is \(time). \(title). \(description). Wake up right now!"
        } else {
            return "Alarm! It is \(time). \(description)."
        }
    }
    
    // MARK: - Template Rendering
    
    public static func render(
        template: String,
        title: String,
        description: String,
        currentTime: String,
        scheduledTime: String,
        overdueMinutes: Int,
        snoozeCount: Int
    ) -> String {
        let effectiveOverdue = max(5, overdueMinutes)
        // Whoever is being woken up always needs to hear the time, whichever roast comes up.
        let complete = template.contains("{currentTime}") ? template : "It is {currentTime}. " + template
        return complete
            .replacingOccurrences(of: "{title}", with: title)
            .replacingOccurrences(of: "{description}", with: description)
            .replacingOccurrences(of: "{currentTime}", with: currentTime)
            .replacingOccurrences(of: "{scheduledTime}", with: scheduledTime)
            .replacingOccurrences(of: "{overdueMinutes}", with: "\(effectiveOverdue)")
            .replacingOccurrences(of: "{snoozeCount}", with: "\(max(1, snoozeCount))")
    }
    
    public static func randomSarcasticMessage(
        title: String,
        description: String,
        currentTime: String,
        scheduledTime: String,
        overdueMinutes: Int,
        snoozeCount: Int
    ) -> String {
        let template = sarcasticOverdueTemplates.randomElement() ?? "{title}. {description}."
        return render(
            template: template,
            title: title,
            description: description,
            currentTime: currentTime,
            scheduledTime: scheduledTime,
            overdueMinutes: overdueMinutes,
            snoozeCount: snoozeCount
        )
    }
}

