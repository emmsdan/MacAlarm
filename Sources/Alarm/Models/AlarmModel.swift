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
    public var snoozeMinutes: Int
    public var isSnoozed: Bool
    public var snoozeUntil: Date?
    public var snoozeCount: Int
    public var sarcasticSnoozeEnabled: Bool
    public var lastTriggeredDate: Date?
    public var updatedAt: Date?
    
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
        case snoozeMinutes
        case isSnoozed
        case snoozeUntil
        case snoozeCount
        case sarcasticSnoozeEnabled
        case lastTriggeredDate
        case updatedAt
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
        snoozeMinutes: Int = 9,
        isSnoozed: Bool = false,
        snoozeUntil: Date? = nil,
        snoozeCount: Int = 0,
        sarcasticSnoozeEnabled: Bool = true,
        lastTriggeredDate: Date? = nil,
        updatedAt: Date? = Date()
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
        self.snoozeMinutes = snoozeMinutes
        self.isSnoozed = isSnoozed
        self.snoozeUntil = snoozeUntil
        self.snoozeCount = snoozeCount
        self.sarcasticSnoozeEnabled = sarcasticSnoozeEnabled
        self.lastTriggeredDate = lastTriggeredDate
        self.updatedAt = updatedAt ?? Date()
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        self.title = (try? container.decodeIfPresent(String.self, forKey: .title)) ?? "Alarm"
        self.description = (try? container.decodeIfPresent(String.self, forKey: .description)) ?? ""
        self.hour = (try? container.decodeIfPresent(Int.self, forKey: .hour)) ?? 7
        self.minute = (try? container.decodeIfPresent(Int.self, forKey: .minute)) ?? 30
        self.repeatDays = (try? container.decodeIfPresent([Int].self, forKey: .repeatDays)) ?? []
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
        self.snoozeMinutes = (try? container.decodeIfPresent(Int.self, forKey: .snoozeMinutes)) ?? 9
        self.isSnoozed = (try? container.decodeIfPresent(Bool.self, forKey: .isSnoozed)) ?? false
        self.snoozeUntil = try? container.decodeIfPresent(Date.self, forKey: .snoozeUntil)
        self.snoozeCount = (try? container.decodeIfPresent(Int.self, forKey: .snoozeCount)) ?? 0
        self.sarcasticSnoozeEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .sarcasticSnoozeEnabled)) ?? true
        self.lastTriggeredDate = try? container.decodeIfPresent(Date.self, forKey: .lastTriggeredDate)
        self.updatedAt = try? container.decodeIfPresent(Date.self, forKey: .updatedAt)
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
    
    public var formattedTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        var comps = DateComponents()
        comps.hour = hour
        comps.minute = minute
        if let date = Calendar.current.date(from: comps) {
            return formatter.string(from: date)
        }
        return String(format: "%02d:%02d", hour, minute)
    }
    
    public var timeOnly24Hour: String {
        return String(format: "%02d:%02d", hour, minute)
    }
    
    public var repeatDaysSummary: String {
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
    
    public func nextTriggerDate(from now: Date = Date()) -> Date? {
        let calendar = Calendar.current
        
        // If currently snoozed, check snooze date
        if isSnoozed, let snoozeUntil = snoozeUntil {
            if snoozeUntil > now {
                return snoozeUntil
            }
        }
        
        guard isEnabled else { return nil }
        
        var dateComponents = DateComponents()
        dateComponents.hour = hour
        dateComponents.minute = minute
        dateComponents.second = 0
        
        if repeatDays.isEmpty {
            // One-time alarm
            var candidate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now)!
            if candidate <= now {
                candidate = calendar.date(byAdding: .day, value: 1, to: candidate)!
            }
            return candidate
        } else {
            // Recurring alarm on specific weekdays
            var nextDate: Date? = nil
            for day in 0...7 {
                guard let candidateDay = calendar.date(byAdding: .day, value: day, to: now) else { continue }
                let weekday = calendar.component(.weekday, from: candidateDay)
                if repeatDays.contains(weekday) {
                    guard let candidate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: candidateDay) else { continue }
                    if candidate > now {
                        if nextDate == nil || candidate < nextDate! {
                            nextDate = candidate
                        }
                    }
                }
            }
            return nextDate
        }
    }
}
