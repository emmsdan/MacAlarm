import Foundation
import Combine

private struct LossyDecodableAlarm: Decodable {
    let alarm: AlarmItem?
    init(from decoder: Decoder) throws {
        self.alarm = try? AlarmItem(from: decoder)
    }
}

@MainActor
public final class AlarmStore: ObservableObject {
    public static let shared = AlarmStore()
    
    @Published public var alarms: [AlarmItem] = []
    @Published public var currentlyRingingAlarm: AlarmItem? = nil
    @Published public var currentTime: Date = Date()
    
    private var timer: Timer?
    private let storageDir: URL
    private let saveFileURL: URL
    private let backupFileURL: URL
    private let deletedFileURL: URL
    private let isDefaultStorage: Bool
    private let enableCloudSync: Bool
    private let userDefaultsBackupKey = "com.alarm.macapp.alarmsBackup"
    public private(set) var deletedAlarmIds: [String: TimeInterval] = [:]
    
    public init(storageDirectory: URL? = nil, enableCloudSync: Bool = true) {
        if let customDir = storageDirectory {
            self.storageDir = customDir
            self.isDefaultStorage = false
            self.enableCloudSync = enableCloudSync
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.storageDir = appSupport.appendingPathComponent("com.alarm.macapp", isDirectory: true)
            self.isDefaultStorage = true
            self.enableCloudSync = enableCloudSync
        }
        try? FileManager.default.createDirectory(at: self.storageDir, withIntermediateDirectories: true)
        self.saveFileURL = self.storageDir.appendingPathComponent("alarms.json")
        self.backupFileURL = self.storageDir.appendingPathComponent("alarms.backup.json")
        self.deletedFileURL = self.storageDir.appendingPathComponent("deleted_alarms.json")
        
        loadDeletedAlarms()
        loadAlarms()
        startHeartbeat()
    }
    
    // MARK: - Heartbeat & Check Loop
    
    private func startHeartbeat() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
    }
    
    private func tick() {
        let now = Date()
        self.currentTime = now
        
        // If already ringing an alarm, don't trigger another concurrently
        if currentlyRingingAlarm != nil {
            return
        }
        
        let calendar = Calendar.current
        let currentHour = calendar.component(.hour, from: now)
        let currentMinute = calendar.component(.minute, from: now)
        let currentWeekday = calendar.component(.weekday, from: now)
        
        for (index, alarm) in alarms.enumerated() {
            guard alarm.isEnabled else { continue }
            
            // Check snoozed alarms
            if alarm.isSnoozed, let snoozeUntil = alarm.snoozeUntil {
                if now >= snoozeUntil {
                    // Snooze elapsed! Trigger!
                    var updated = alarm
                    updated.isSnoozed = false
                    updated.snoozeUntil = nil
                    alarms[index] = updated
                    saveAlarms()
                    triggerAlarm(updated)
                    return
                }
                continue
            }
            
            // Regular schedule check
            if alarm.hour == currentHour && alarm.minute == currentMinute {
                // Verify weekday matches if recurring
                if !alarm.repeatDays.isEmpty && !alarm.repeatDays.contains(currentWeekday) {
                    continue
                }
                
                // Prevent multiple triggers in the same minute
                if let lastTrigger = alarm.lastTriggeredDate,
                   calendar.isDate(lastTrigger, equalTo: now, toGranularity: .minute) {
                    continue
                }
                
                // Trigger!
                var updated = alarm
                updated.lastTriggeredDate = now
                updated.snoozeCount = 0
                if alarm.repeatDays.isEmpty {
                    // One-time alarm will be disabled when dismissed
                }
                alarms[index] = updated
                saveAlarms()
                triggerAlarm(updated)
                return
            }
        }
    }
    
    // MARK: - Alarm Trigger, Dismiss, Snooze
    
    public func triggerAlarm(_ alarm: AlarmItem) {
        self.currentlyRingingAlarm = alarm
        
        // Prevent display sleep
        SleepAssertionManager.shared.preventSleep(reason: "Alarm: \(alarm.title)")
        
        // Block screen fullscreen
        FullScreenAlarmManager.shared.showFullScreen(for: alarm)
        
        // Play sound and sing description loud
        AudioEngine.shared.startRinging(for: alarm)
    }
    
    public func testTriggerAlarm(_ alarm: AlarmItem) {
        triggerAlarm(alarm)
    }
    
    public func dismissCurrentlyRinging() {
        guard let alarm = currentlyRingingAlarm else { return }
        
        AudioEngine.shared.stopRinging()
        FullScreenAlarmManager.shared.dismiss()
        SleepAssertionManager.shared.releaseSleep()
        
        if let idx = alarms.firstIndex(where: { $0.id == alarm.id }) {
            var updated = alarms[idx]
            updated.isSnoozed = false
            updated.snoozeUntil = nil
            updated.snoozeCount = 0
            if updated.repeatDays.isEmpty {
                // One-time alarm gets turned off after dismissal
                updated.isEnabled = false
            }
            updated.updatedAt = Date()
            alarms[idx] = updated
            saveAlarms()
            if enableCloudSync {
                RedisSyncService.shared.pushAlarmsToRedis(alarms, action: .remoteDismiss, triggeredAlarm: updated)
            }
        }
        
        self.currentlyRingingAlarm = nil
    }
    
    public func snoozeCurrentlyRinging(customMinutes: Int? = nil) {
        guard let alarm = currentlyRingingAlarm else { return }
        
        AudioEngine.shared.stopRinging()
        FullScreenAlarmManager.shared.dismiss()
        SleepAssertionManager.shared.releaseSleep()
        
        let minutes = customMinutes ?? alarm.snoozeMinutes
        let snoozeDate = Date().addingTimeInterval(Double(minutes * 60))
        
        if let idx = alarms.firstIndex(where: { $0.id == alarm.id }) {
            var updated = alarms[idx]
            updated.isSnoozed = true
            updated.snoozeUntil = snoozeDate
            updated.snoozeCount += 1
            updated.updatedAt = Date()
            alarms[idx] = updated
            saveAlarms()
            if enableCloudSync {
                RedisSyncService.shared.pushAlarmsToRedis(alarms, action: .remoteSnooze, triggeredAlarm: updated)
            }
        }
        
        self.currentlyRingingAlarm = nil
    }
    
    // MARK: - CRUD
    
    public func addAlarm(_ alarm: AlarmItem) {
        var updated = alarm
        updated.updatedAt = Date()
        deletedAlarmIds.removeValue(forKey: updated.id.uuidString)
        saveDeletedAlarms()
        
        alarms.append(updated)
        sortAlarms()
        saveAlarms()
        if enableCloudSync {
            RedisSyncService.shared.pushAlarmsToRedis(alarms, action: .upsertAlarm, triggeredAlarm: updated)
        }
    }
    
    public func updateAlarm(_ alarm: AlarmItem) {
        if let idx = alarms.firstIndex(where: { $0.id == alarm.id }) {
            var updated = alarm
            updated.updatedAt = Date()
            alarms[idx] = updated
            sortAlarms()
            saveAlarms()
            if enableCloudSync {
                RedisSyncService.shared.pushAlarmsToRedis(alarms, action: .upsertAlarm, triggeredAlarm: updated)
            }
        }
    }
    
    public func deleteAlarm(id: UUID) {
        if let target = alarms.first(where: { $0.id == id }) {
            alarms.removeAll { $0.id == id }
            deletedAlarmIds[id.uuidString] = Date().timeIntervalSince1970
            saveDeletedAlarms()
            saveAlarms(allowEmptyBackupOverwrite: true)
            if enableCloudSync {
                RedisSyncService.shared.pushAlarmsToRedis(alarms, action: .deleteAlarm, triggeredAlarm: target)
            }
        }
    }
    
    public func toggleAlarm(id: UUID) {
        if let idx = alarms.firstIndex(where: { $0.id == id }) {
            alarms[idx].isEnabled.toggle()
            if !alarms[idx].isEnabled {
                alarms[idx].isSnoozed = false
                alarms[idx].snoozeUntil = nil
                alarms[idx].snoozeCount = 0
            }
            alarms[idx].updatedAt = Date()
            let updated = alarms[idx]
            saveAlarms()
            if enableCloudSync {
                RedisSyncService.shared.pushAlarmsToRedis(alarms, action: .upsertAlarm, triggeredAlarm: updated)
            }
        }
    }
    
    public func syncAllToRemote() {
        guard enableCloudSync else { return }
        RedisSyncService.shared.pushAlarmsToRedis(alarms, action: .syncAll)
    }
    
    // MARK: - Remote Merging
    
    public func mergeRemoteAlarms(
        _ remoteAlarms: [AlarmItem],
        remoteLastUpdated: Date? = nil,
        remoteDeviceId: String? = nil,
        remoteDeletedIds: [String: TimeInterval]? = nil
    ) {
        // Ignore loopback if sender is this device, UNLESS local alarms were lost/empty and remote has alarms
        if let devId = remoteDeviceId, devId == RedisSyncService.shared.deviceId {
            if !alarms.isEmpty || remoteAlarms.isEmpty {
                return
            }
        }
        
        // 1. Merge tombstones
        if let remoteDeleted = remoteDeletedIds {
            for (idStr, timestamp) in remoteDeleted {
                if let existing = deletedAlarmIds[idStr] {
                    deletedAlarmIds[idStr] = max(existing, timestamp)
                } else {
                    deletedAlarmIds[idStr] = timestamp
                }
            }
            saveDeletedAlarms()
        }
        
        var merged = alarms
        var hasRemoteUpdates = false
        var hasLocalAhead = false
        
        // 2. Remove any local alarms that were deleted remotely
        merged.removeAll { alarm in
            if let delTime = deletedAlarmIds[alarm.id.uuidString] {
                let alarmTime = alarm.safeUpdatedAt.timeIntervalSince1970
                if delTime >= alarmTime {
                    hasRemoteUpdates = true
                    return true
                }
            }
            return false
        }
        
        // 3. Process remote alarms
        for remote in remoteAlarms {
            let remoteIdStr = remote.id.uuidString
            if let delTime = deletedAlarmIds[remoteIdStr] {
                let remoteTime = remote.safeUpdatedAt.timeIntervalSince1970
                if delTime >= remoteTime {
                    continue
                }
            }
            
            if let localIdx = merged.firstIndex(where: { $0.id == remote.id }) {
                let local = merged[localIdx]
                if remote.safeUpdatedAt > local.safeUpdatedAt {
                    merged[localIdx] = remote
                    hasRemoteUpdates = true
                } else if local.safeUpdatedAt > remote.safeUpdatedAt {
                    hasLocalAhead = true
                }
            } else {
                merged.append(remote)
                hasRemoteUpdates = true
            }
        }
        
        // 4. Check if local has items that remote lacks (created offline)
        for local in alarms {
            if !remoteAlarms.contains(where: { $0.id == local.id }) && deletedAlarmIds[local.id.uuidString] == nil {
                hasLocalAhead = true
            }
        }
        
        if hasRemoteUpdates {
            self.alarms = merged
            sortAlarms()
            saveAlarms()
            NotificationCenter.default.post(name: .alarmsUpdatedFromRemote, object: nil)
        }
        
        // 5. If local had newer changes, push the complete merged set to Redis so remote catches up
        if hasLocalAhead && enableCloudSync {
            RedisSyncService.shared.pushAlarmsToRedis(self.alarms, action: .syncAll)
        }
    }
    
    public func sortAlarms() {
        alarms.sort { (a, b) -> Bool in
            if a.hour != b.hour {
                return a.hour < b.hour
            }
            return a.minute < b.minute
        }
    }
    
    // MARK: - Next Upcoming Alarm
    
    public var nextUpcomingAlarm: (alarm: AlarmItem, triggerDate: Date)? {
        let now = Date()
        var upcoming: (alarm: AlarmItem, triggerDate: Date)? = nil
        
        for alarm in alarms where alarm.isEnabled {
            if let trigger = alarm.nextTriggerDate(from: now) {
                if upcoming == nil || trigger < upcoming!.triggerDate {
                    upcoming = (alarm, trigger)
                }
            }
        }
        
        return upcoming
    }
    
    public var nextUpcomingSummary: String {
        guard let next = nextUpcomingAlarm else {
            return "No alarms scheduled"
        }
        
        let diff = Int(next.triggerDate.timeIntervalSince(Date()))
        if diff <= 0 {
            return "Alarm due now"
        }
        
        let hours = diff / 3600
        let minutes = (diff % 3600) / 60
        
        if hours > 0 {
            return "Next alarm in \(hours)h \(minutes)m (\(next.alarm.formattedTime))"
        } else {
            return "Next alarm in \(minutes)m (\(next.alarm.formattedTime))"
        }
    }
    
    // MARK: - Persistence
    
    public static func decodeAlarmsResiliently(from data: Data) -> [AlarmItem]? {
        let decoder = JSONDecoder()
        if let strict = try? decoder.decode([AlarmItem].self, from: data) {
            return strict
        }
        if let lossy = try? decoder.decode([LossyDecodableAlarm].self, from: data) {
            let recovered = lossy.compactMap(\.alarm)
            if !recovered.isEmpty || lossy.isEmpty {
                return recovered
            }
        }
        return nil
    }
    
    private func loadAlarms() {
        var loadedAlarms: [AlarmItem]? = nil
        var primaryFileExisted = false
        var fallbackTimestamp = Date()
        
        if FileManager.default.fileExists(atPath: saveFileURL.path) {
            primaryFileExisted = true
            if let attrs = try? FileManager.default.attributesOfItem(atPath: saveFileURL.path),
               let modDate = attrs[.modificationDate] as? Date {
                fallbackTimestamp = modDate
            }
            if let data = try? Data(contentsOf: saveFileURL), !data.isEmpty {
                if let decoded = Self.decodeAlarmsResiliently(from: data) {
                    loadedAlarms = decoded
                } else {
                    // Preserve unreadable primary file for safety before trying backups
                    let corruptedURL = storageDir.appendingPathComponent("alarms.corrupted.json")
                    try? data.write(to: corruptedURL, options: .atomic)
                }
            }
        }
        
        // Try backup file or UserDefaults backup if primary failed or was unexpectedly wiped
        if loadedAlarms == nil || (loadedAlarms?.isEmpty == true && hasUnaccountedBackupAlarms()) {
            if let backup = readBackupAlarms(), !backup.isEmpty {
                loadedAlarms = backup
            }
        }
        
        // Try legacy app support directories if still nil on default storage
        if loadedAlarms == nil && isDefaultStorage {
            if let migrated = loadFromLegacyLocations(), !migrated.isEmpty {
                loadedAlarms = migrated
            }
        }
        
        if var resolved = loadedAlarms {
            // Backfill updatedAt on legacy alarms so cloud sync / tombstones never treat them as Date.distantPast
            var didBackfill = false
            for i in resolved.indices {
                if resolved[i].updatedAt == nil {
                    resolved[i].updatedAt = fallbackTimestamp
                    didBackfill = true
                }
            }
            self.alarms = resolved
            sortAlarms()
            if didBackfill || !primaryFileExisted {
                saveAlarms()
            }
            return
        }
        
        // If primary file existed on disk and couldn't be decoded, do not overwrite it with defaults
        if primaryFileExisted {
            self.alarms = []
            return
        }
        
        // Defaults on first launch only
        self.alarms = [
            AlarmItem(
                title: "Morning Wake Up",
                description: "Rise and shine! Time to conquer the day with high energy!",
                hour: 7,
                minute: 30,
                repeatDays: [2, 3, 4, 5, 6], // Weekdays
                isEnabled: true,
                soundType: .digitalBeep,
                singVoiceEnabled: true,
                volumeBlast: true,
                challengeType: .instantClick,
                snoozeMinutes: 9
            ),
            AlarmItem(
                title: "Midday Reset & Hydration",
                description: "Step away from screens, drink a tall glass of cold water, and stretch your body!",
                hour: 13,
                minute: 0,
                repeatDays: [2, 3, 4, 5, 6],
                isEnabled: false,
                soundType: .harmoniousWake,
                singVoiceEnabled: true,
                volumeBlast: true,
                challengeType: .instantClick,
                snoozeMinutes: 5
            )
        ]
        sortAlarms()
        saveAlarms()
    }
    
    private func readBackupAlarms() -> [AlarmItem]? {
        if FileManager.default.fileExists(atPath: backupFileURL.path),
           let data = try? Data(contentsOf: backupFileURL),
           let decoded = Self.decodeAlarmsResiliently(from: data),
           !decoded.isEmpty {
            return decoded.filter { deletedAlarmIds[$0.id.uuidString] == nil }
        }
        if isDefaultStorage,
           let data = UserDefaults.standard.data(forKey: userDefaultsBackupKey),
           let decoded = Self.decodeAlarmsResiliently(from: data),
           !decoded.isEmpty {
            return decoded.filter { deletedAlarmIds[$0.id.uuidString] == nil }
        }
        return nil
    }
    
    private func hasUnaccountedBackupAlarms() -> Bool {
        guard let backup = readBackupAlarms() else { return false }
        return !backup.isEmpty
    }
    
    private func loadFromLegacyLocations() -> [AlarmItem]? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let legacyFolders = [
            "MacAlarm Now",
            "MacAlarm",
            "com.hexify.macalarmnow",
            "com.hexify.realalarm"
        ]
        for folder in legacyFolders {
            let candidate = appSupport.appendingPathComponent(folder, isDirectory: true).appendingPathComponent("alarms.json")
            if FileManager.default.fileExists(atPath: candidate.path),
               let data = try? Data(contentsOf: candidate),
               let decoded = Self.decodeAlarmsResiliently(from: data),
               !decoded.isEmpty {
                return decoded
            }
        }
        return nil
    }
    
    public func saveAlarms(allowEmptyBackupOverwrite: Bool = false) {
        do {
            let data = try JSONEncoder().encode(alarms)
            try data.write(to: saveFileURL, options: .atomic)
            if !alarms.isEmpty || allowEmptyBackupOverwrite {
                try? data.write(to: backupFileURL, options: .atomic)
                if isDefaultStorage {
                    UserDefaults.standard.set(data, forKey: userDefaultsBackupKey)
                }
            }
        } catch {
            print("Failed to save alarms: \(error)")
        }
    }
    
    private func loadDeletedAlarms() {
        guard FileManager.default.fileExists(atPath: deletedFileURL.path) else { return }
        do {
            let data = try Data(contentsOf: deletedFileURL)
            let decoded = try JSONDecoder().decode([String: TimeInterval].self, from: data)
            // Prune tombstones older than 30 days
            let cutoff = Date().addingTimeInterval(-30 * 24 * 3600).timeIntervalSince1970
            self.deletedAlarmIds = decoded.filter { $0.value > cutoff }
        } catch {
            print("Failed to load deleted alarms: \(error)")
        }
    }
    
    private func saveDeletedAlarms() {
        do {
            let data = try JSONEncoder().encode(deletedAlarmIds)
            try data.write(to: deletedFileURL, options: .atomic)
        } catch {
            print("Failed to save deleted alarms: \(error)")
        }
    }
}
