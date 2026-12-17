import Foundation

public struct SyncSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var email: String
    
    // Internal/Advanced server overrides if specified via env or file
    public var customHost: String?
    public var customPort: Int?
    public var customPassword: String?
    public var customUseTLS: Bool?
    public var customChannel: String?
    
    public init(
        isEnabled: Bool = false,
        email: String = "",
        customHost: String? = nil,
        customPort: Int? = nil,
        customPassword: String? = nil,
        customUseTLS: Bool? = nil,
        customChannel: String? = nil
    ) {
        self.isEnabled = isEnabled
        self.email = email
        self.customHost = customHost
        self.customPort = customPort
        self.customPassword = customPassword
        self.customUseTLS = customUseTLS
        self.customChannel = customChannel
    }
    
    public var activeChannel: String {
        if let custom = customChannel, !custom.trimmingCharacters(in: .whitespaces).isEmpty {
            return custom.trimmingCharacters(in: .whitespaces)
        }
        let cleanEmail = email.lowercased().trimmingCharacters(in: .whitespaces)
        if cleanEmail.isEmpty {
            return "macalarm:sync:default"
        }
        // Normalize email to safe channel name
        let safeName = cleanEmail.replacingOccurrences(of: "@", with: "_at_").replacingOccurrences(of: ".", with: "_")
        let prefix = SyncEnvironment.values["REDIS_CHANNEL_PREFIX"] ?? "macalarm:sync:"
        return "\(prefix)\(safeName)"
    }
    
    public var activeDataKey: String {
        let cleanEmail = email.lowercased().trimmingCharacters(in: .whitespaces)
        let safeName = cleanEmail.isEmpty ? "default" : cleanEmail.replacingOccurrences(of: "@", with: "_at_").replacingOccurrences(of: ".", with: "_")
        let prefix = SyncEnvironment.values["REDIS_KEY_PREFIX"] ?? "macalarm:data:"
        return "\(prefix)\(safeName):alarms"
    }
}

public struct RemoteSyncContainer: Codable, Sendable {
    public var lastUpdated: Date
    public var deviceId: String
    public var email: String
    public var alarms: [AlarmItem]
    public var deletedAlarmIds: [String: TimeInterval]?
    
    public init(
        lastUpdated: Date = Date(),
        deviceId: String,
        email: String,
        alarms: [AlarmItem],
        deletedAlarmIds: [String: TimeInterval]? = nil
    ) {
        self.lastUpdated = lastUpdated
        self.deviceId = deviceId
        self.email = email
        self.alarms = alarms
        self.deletedAlarmIds = deletedAlarmIds
    }
}

public enum SyncAction: String, Codable, Sendable {
    case syncAll = "sync_all"
    case upsertAlarm = "upsert_alarm"
    case deleteAlarm = "delete_alarm"
    case remoteTrigger = "remote_trigger"
    case remoteDismiss = "remote_dismiss"
    case remoteSnooze = "remote_snooze"
}

public struct SyncMessage: Codable, Sendable {
    public var eventId: String
    public var senderDeviceId: String
    public var email: String
    public var timestamp: TimeInterval
    public var action: SyncAction
    public var alarm: AlarmItem?
    public var alarms: [AlarmItem]?
    
    public init(
        eventId: String = UUID().uuidString,
        senderDeviceId: String,
        email: String,
        timestamp: TimeInterval = Date().timeIntervalSince1970,
        action: SyncAction,
        alarm: AlarmItem? = nil,
        alarms: [AlarmItem]? = nil
    ) {
        self.eventId = eventId
        self.senderDeviceId = senderDeviceId
        self.email = email
        self.timestamp = timestamp
        self.action = action
        self.alarm = alarm
        self.alarms = alarms
    }
}
