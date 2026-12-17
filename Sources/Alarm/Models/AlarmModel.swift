import Foundation

public enum SoundType: String, Codable, CaseIterable, Identifiable, Sendable {
    case digitalBeep = "digital_beep"
    case twinBell = "twin_bell"
    case emergencySiren = "emergency_siren"
    case harmoniousWake = "harmonious_wake"
    case customAudio = "custom_audio"
    
    public var id: String { rawValue }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? SoundType.digitalBeep.rawValue
        self = SoundType(rawValue: raw) ?? .digitalBeep
    }
    
    public var displayName: String {
        switch self {
        case .digitalBeep: return "Digital Pulse Beeps"
        case .twinBell: return "Mechanical Twin-Bell"
        case .emergencySiren: return "Emergency Red Siren"
        case .harmoniousWake: return "Harmonious Marimba Chime"
        case .customAudio: return "Custom Audio File"
        }
    }
    
    public var iconName: String {
        switch self {
        case .digitalBeep: return "waveform.path.badge.plus"
        case .twinBell: return "bell.badge.fill"
        case .emergencySiren: return "light.beacon.max.fill"
        case .harmoniousWake: return "music.note"
        case .customAudio: return "music.quarternote.3"
        }
    }
    
    public var descriptionText: String {
        switch self {
        case .digitalBeep: return "Sharp, high-frequency digital pulses designed for rapid awakening"
        case .twinBell: return "Resonant dual-frequency mechanical hammer bell strikes"
        case .emergencySiren: return "High-intensity oscillating siren with maximum psychoacoustic urgency"
        case .harmoniousWake: return "Uplifting warm major-chord resonance that builds momentum"
        case .customAudio: return "Loops your custom audio file (MP3, WAV, M4A, AIFF, CAF)"
        }
    }
}

public enum ChallengeType: String, Codable, CaseIterable, Identifiable, Sendable {
    case instantClick = "instant_click"
    case holdToDismiss = "hold_to_dismiss"
    case mathChallenge = "math_challenge"
    
    public var id: String { rawValue }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ChallengeType.instantClick.rawValue
        self = ChallengeType(rawValue: raw) ?? .instantClick
    }
    
    public var displayName: String {
        switch self {
        case .instantClick: return "Standard Dismiss"
        case .holdToDismiss: return "Hold for 3 Seconds"
        case .mathChallenge: return "Solve Math Problem"
        }
    }
    
    public var iconName: String {
        switch self {
        case .instantClick: return "hand.tap.fill"
        case .holdToDismiss: return "clock.arrow.circlepath"
        case .mathChallenge: return "function"
        }
    }
    
    public var descriptionText: String {
        switch self {
        case .instantClick: return "Single click or tap to dismiss"
        case .holdToDismiss: return "Must press and hold for 3 uninterrupted seconds"
        case .mathChallenge: return "Requires solving a wake-up arithmetic question to stop"
        }
    }
}

public enum MathDifficulty: String, Codable, CaseIterable, Identifiable, Sendable {
    case easy
    case hard
    
    public var id: String { rawValue }
    
    public init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
        self = MathDifficulty(rawValue: raw) ?? .easy
    }
    
    public var displayName: String {
        switch self {
        case .easy: return "Easy (28 + 19)"
        case .hard: return "Hard (17 × 12 + 48)"
        }
    }
}

public struct AlarmItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var description: String
    public var hour: Int
    public var minute: Int
    public var repeatDays: [Int] // 1 = Sunday, 2 = Monday, ..., 7 = Saturday. Empty = one-time.
    public var isEnabled: Bool
    public var soundType: SoundType
    public var customSoundPath: String?
    public var customSoundName: String?
    public var singVoiceEnabled: Bool
    public var voiceIdentifier: String?
    public var voiceRate: Float
    public var voicePitch: Float
    public var volumeBlast: Bool
    public var challengeType: ChallengeType
    /// How many problems in a row must be solved when `challengeType` is `.mathChallenge`.
    public var mathProblemCount: Int
    public var mathDifficulty: MathDifficulty
    public var snoozeEnabled: Bool
    public var snoozeMinutes: Int
    public var isSnoozed: Bool
    public var snoozeUntil: Date?
    public var snoozeCount: Int
    public var sarcasticSnoozeEnabled: Bool
    public var lastTriggeredDate: Date?
    public var updatedAt: Date?
    /// Exact moment a timer goes off. `nil` for regular alarms, which follow `hour`/`minute`.
    public var fireDate: Date?
    /// Decoded from a version that doesn't know the settings listed in `adoptingNewerSettings(from:)`.
    var lacksNewerSettings = false
    
    enum CodingKeys: String, CodingKey {
        case id
        case title
        case description
        case hour
        case minute
        case repeatDays
        case isEnabled
        case soundType
        case customSoundPath
        case customSoundName
        case singVoiceEnabled
        case voiceIdentifier
        case voiceRate
        case voicePitch
        case volumeBlast
        case challengeType
        case mathProblemCount
        case mathDifficulty
        case snoozeEnabled
        case snoozeMinutes
        case isSnoozed
        case snoozeUntil
        case snoozeCount
        case sarcasticSnoozeEnabled
        case lastTriggeredDate
        case updatedAt
        case fireDate
    }
    
    public init(
        id: UUID = UUID(),
        title: String,
        description: String = "",
        hour: Int,
        minute: Int,
        repeatDays: [Int] = [],
        isEnabled: Bool = true,
        soundType: SoundType = .digitalBeep,
        customSoundPath: String? = nil,
        customSoundName: String? = nil,
        singVoiceEnabled: Bool = true,
        voiceIdentifier: String? = nil,
        voiceRate: Float = 0.50,
        voicePitch: Float = 1.0,
        volumeBlast: Bool = true,
        challengeType: ChallengeType = .instantClick,
        mathProblemCount: Int = 1,
        mathDifficulty: MathDifficulty = .easy,
        snoozeEnabled: Bool = true,
        snoozeMinutes: Int = 9,
        isSnoozed: Bool = false,
        snoozeUntil: Date? = nil,
        snoozeCount: Int = 0,
        sarcasticSnoozeEnabled: Bool = true,
        lastTriggeredDate: Date? = nil,
        updatedAt: Date? = Date(),
        fireDate: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.hour = hour
        self.minute = minute
        self.repeatDays = repeatDays
        self.isEnabled = isEnabled
        self.soundType = soundType
        self.customSoundPath = customSoundPath
        self.customSoundName = customSoundName
        self.singVoiceEnabled = singVoiceEnabled
        self.voiceIdentifier = voiceIdentifier
        self.voiceRate = voiceRate
        self.voicePitch = voicePitch
        self.volumeBlast = volumeBlast
        self.challengeType = challengeType
        self.mathProblemCount = mathProblemCount
        self.mathDifficulty = mathDifficulty
        self.snoozeEnabled = snoozeEnabled
        self.snoozeMinutes = snoozeMinutes
        self.isSnoozed = isSnoozed
        self.snoozeUntil = snoozeUntil
        self.snoozeCount = snoozeCount
        self.sarcasticSnoozeEnabled = sarcasticSnoozeEnabled
        self.lastTriggeredDate = lastTriggeredDate
        self.updatedAt = updatedAt ?? Date()
        self.fireDate = fireDate
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        self.title = (try? container.decodeIfPresent(String.self, forKey: .title)) ?? "Alarm"
        self.description = (try? container.decodeIfPresent(String.self, forKey: .description)) ?? ""
        // Clamped: these can arrive corrupted from disk or from another device.
        self.hour = min(23, max(0, (try? container.decodeIfPresent(Int.self, forKey: .hour)) ?? 7))
        self.minute = min(59, max(0, (try? container.decodeIfPresent(Int.self, forKey: .minute)) ?? 30))
        self.repeatDays = Set((try? container.decodeIfPresent([Int].self, forKey: .repeatDays)) ?? [])
            .filter { (1...7).contains($0) }
            .sorted()
        self.isEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .isEnabled)) ?? true
        self.soundType = (try? container.decodeIfPresent(SoundType.self, forKey: .soundType)) ?? .digitalBeep
        self.customSoundPath = try? container.decodeIfPresent(String.self, forKey: .customSoundPath)
        self.customSoundName = try? container.decodeIfPresent(String.self, forKey: .customSoundName)
        self.singVoiceEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .singVoiceEnabled)) ?? true
        self.voiceIdentifier = try? container.decodeIfPresent(String.self, forKey: .voiceIdentifier)
        self.voiceRate = (try? container.decodeIfPresent(Float.self, forKey: .voiceRate)) ?? 0.50
        self.voicePitch = (try? container.decodeIfPresent(Float.self, forKey: .voicePitch)) ?? 1.0
        self.volumeBlast = (try? container.decodeIfPresent(Bool.self, forKey: .volumeBlast)) ?? true
        self.challengeType = (try? container.decodeIfPresent(ChallengeType.self, forKey: .challengeType)) ?? .instantClick
        self.mathProblemCount = min(10, max(1, (try? container.decodeIfPresent(Int.self, forKey: .mathProblemCount)) ?? 1))
        self.mathDifficulty = (try? container.decodeIfPresent(MathDifficulty.self, forKey: .mathDifficulty)) ?? .easy
        self.snoozeEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .snoozeEnabled)) ?? true
        self.snoozeMinutes = min(120, max(1, (try? container.decodeIfPresent(Int.self, forKey: .snoozeMinutes)) ?? 9))
        self.isSnoozed = (try? container.decodeIfPresent(Bool.self, forKey: .isSnoozed)) ?? false
        self.snoozeUntil = (try? container.decodeIfPresent(Date.self, forKey: .snoozeUntil)).map(Self.withinAYear)
        self.snoozeCount = min(1000, max(0, (try? container.decodeIfPresent(Int.self, forKey: .snoozeCount)) ?? 0))
        self.sarcasticSnoozeEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .sarcasticSnoozeEnabled)) ?? true
        self.lastTriggeredDate = try? container.decodeIfPresent(Date.self, forKey: .lastTriggeredDate)
        self.updatedAt = try? container.decodeIfPresent(Date.self, forKey: .updatedAt)
        self.fireDate = (try? container.decodeIfPresent(Date.self, forKey: .fireDate)).map(Self.withinAYear)
        self.lacksNewerSettings = !container.contains(.snoozeEnabled)
    }
    
    private static func withinAYear(_ date: Date) -> Date {
        let year: TimeInterval = 366 * 24 * 3600
        return min(Date(timeIntervalSinceNow: year), max(Date(timeIntervalSinceNow: -year), date))
    }
    
    /// Fills in what an older version left out when it sent back an alarm this Mac already knows.
    func adoptingNewerSettings(from known: AlarmItem) -> AlarmItem {
        guard lacksNewerSettings else { return self }
        var alarm = self
        alarm.lacksNewerSettings = false
        alarm.mathProblemCount = known.mathProblemCount
        alarm.mathDifficulty = known.mathDifficulty
        alarm.snoozeEnabled = known.snoozeEnabled
        if isEnabled, (hour, minute) == (known.hour, known.minute) { alarm.fireDate = known.fireDate }
        // Just newer than the incomplete copy, so the complete one wins on every device.
        alarm.updatedAt = safeUpdatedAt.addingTimeInterval(0.001)
        return alarm
    }
    
    public func overdueMinutes(from currentDate: Date = Date()) -> Int {
        let calendar = Calendar.current
        let currentHour = calendar.component(.hour, from: currentDate)
        let currentMinute = calendar.component(.minute, from: currentDate)
        let currentTotalMinutes = currentHour * 60 + currentMinute
        let scheduledTotalMinutes = hour * 60 + minute
        var diff = currentTotalMinutes - scheduledTotalMinutes
        if diff < -720 {
            diff += 1440
        }
        return max(0, diff)
    }
    
    public var effectiveSoundDisplayName: String {
        if soundType == .customAudio {
            if let name = customSoundName, !name.trimmingCharacters(in: .whitespaces).isEmpty {
                return name
            }
            if let path = customSoundPath, !path.isEmpty {
                return URL(fileURLWithPath: path).lastPathComponent
            }
        }
        return soundType.displayName
    }
    
    public var safeUpdatedAt: Date {
        return updatedAt ?? Date.distantPast
    }
    
    /// Clock time in the user's own 12/24-hour format.
    public var formattedTime: String {
        wallClockDate.formatted(date: .omitted, time: .shortened)
    }
    
    private var wallClockDate: Date {
        Calendar.current.date(from: DateComponents(year: 2001, month: 1, day: 1, hour: hour, minute: minute))
            ?? Date(timeIntervalSinceReferenceDate: 0)
    }
    
    /// Scheduled time as the (English) announcement voice should say it.
    public var spokenTime: String {
        AnnouncementTemplates.spokenTime(for: wallClockDate)
    }
    
    /// A one-off timer, as opposed to an alarm set for a time of day.
    public var isTimer: Bool { fireDate != nil }
    
    public var repeatDaysSummary: String {
        if isTimer {
            return "Timer"
        }
        if repeatDays.isEmpty {
            return "Once"
        }
        if repeatDays.count == 7 {
            return "Every day"
        }
        let weekdays = [2, 3, 4, 5, 6]
        let weekends = [1, 7]
        let sorted = repeatDays.sorted()
        if sorted == weekdays {
            return "Weekdays"
        }
        if sorted == weekends {
            return "Weekends"
        }
        
        let dayNames = ["", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        return sorted.compactMap { $0 < dayNames.count ? dayNames[$0] : nil }.joined(separator: ", ")
    }
}
