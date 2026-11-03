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
    
     public static let sarcasticOverdueTemplates: [String] = {
        guard let url = Bundle.main.url(
            forResource: "sarcastic_overdue_templates",
            withExtension: "json"
        ) else {
            print("❌ Alarm templates JSON file not found")
            return [ "Hmm, it is {currentTime}. Your \"{title}\", {description}, was scheduled for {scheduledTime}. You are {overdueMinutes} minutes late. Is this productivity or a comedy show?",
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
        }

        do {
            let data = try Data(contentsOf: url)

            return try JSONDecoder().decode(
                [String].self,
                from: data
            )
        } catch {
            print("❌ Failed to load alarm templates: \(error)")
            return []
        }
    }()
    // MARK: - Standard Announcement Templates
    
    public static let standardTemplates: [String] = [
        "Alarm ringing! Time is {currentTime}. {title}. {description}.",
        "Attention! Time is {currentTime}. {title}. {description}. Wake up right now!",
        "Alarm! It is {currentTime}. {title}. {description}."
    ]
    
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
        return template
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
        let template = sarcasticOverdueTemplates.randomElement() ?? sarcasticOverdueTemplates[0]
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

