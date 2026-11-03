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
    
    public static let sarcasticOverdueTemplates: [String] = [
        "Hmm, it is now {currentTime}. Your \"{title}\", {description}, is over {overdueMinutes} minutes overdue. Is this not a sign of laziness?",
        
        "Excuse me! Your \"{title}\" alarm was set for {scheduledTime}, and it is now {currentTime}. That is {overdueMinutes} minutes late. Are we conquering the day or just conquering the pillow?",
        
        "Well, well, well. {overdueMinutes} minutes past {scheduledTime} for \"{title}\". {description}. The snooze button deserves a raise for how hard you are working it.",
        
        "Reality check! It is {currentTime}. Your \"{title}\", {description}, is {overdueMinutes} minutes overdue. Success does not come from hiding under a blanket.",
        
        "Still in bed at {currentTime}? Your \"{title}\" was scheduled for {scheduledTime}—over {overdueMinutes} minutes ago! Even a sloth would have stretched by now.",
        
        "Breaking news at {currentTime}: \"{title}\" is now {overdueMinutes} minutes behind schedule. {description}. Please prove you have willpower and get up!",
        
        "Hmm, let us do the math. Scheduled for {scheduledTime}, current time {currentTime}. Your \"{title}\", {description}, is {overdueMinutes} minutes overdue. Laziness is calling, hang up the phone!",
        
        "Alert! You have kept \"{title}\" waiting for {overdueMinutes} minutes. {description}. Your future self is watching and shaking their head right now."
    ]
    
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
