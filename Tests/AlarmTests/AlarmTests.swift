import Foundation
import Testing
@testable import Alarm

@MainActor
@Suite("Alarm Synchronization and Menubar Tests")
struct AlarmSyncTests {
    
    private func makeIsolatedTestStore() -> (store: AlarmStore, directory: URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("MacAlarmTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = AlarmStore(storageDirectory: dir, enableCloudSync: false)
        return (store, dir)
    }
    
    @Test func testActiveDataKeyGeneration() {
        var settings = SyncSettings(isEnabled: true, email: "User.Name@Example.com")
        #expect(settings.activeDataKey == "macalarm:data:user_name_at_example_com:alarms")
        
        settings.email = ""
        #expect(settings.activeDataKey == "macalarm:data:default:alarms")
    }
    
    @Test func testRemoteSyncContainerEncodingAndDecoding() throws {
        let alarm = AlarmItem(
            id: UUID(),
            title: "Morning Meeting",
            hour: 9,
            minute: 0,
            repeatDays: [2, 3, 4],
            isEnabled: true,
            updatedAt: Date()
        )
        
        let container = RemoteSyncContainer(
            lastUpdated: Date(),
            deviceId: "test-device-123",
            email: "test@example.com",
            alarms: [alarm],
            deletedAlarmIds: ["deleted-uuid-1": Date().timeIntervalSince1970]
        )
        
        let encoded = try JSONEncoder().encode(container)
        let decoded = try JSONDecoder().decode(RemoteSyncContainer.self, from: encoded)
        
        #expect(decoded.deviceId == "test-device-123")
        #expect(decoded.alarms.count == 1)
        #expect(decoded.alarms.first?.title == "Morning Meeting")
        #expect(decoded.deletedAlarmIds?["deleted-uuid-1"] != nil)
    }
    
    @Test func testBackwardCompatibleAlarmDecodingWithoutUpdatedAt() throws {
        // Simulate legacy JSON from an older app version lacking updatedAt, voice, and customSound fields
        let legacyJson = """
        {
            "id": "\(UUID().uuidString)",
            "title": "Legacy Alarm",
            "description": "Created before updatedAt existed",
            "hour": 8,
            "minute": 15,
            "repeatDays": [2, 4, 6],
            "isEnabled": true,
            "soundType": "digital_beep",
            "singVoiceEnabled": true,
            "volumeBlast": true,
            "challengeType": "instant_click",
            "snoozeMinutes": 9,
            "isSnoozed": false
        }
        """.data(using: .utf8)!
        
        let decoded = try JSONDecoder().decode(AlarmItem.self, from: legacyJson)
        #expect(decoded.title == "Legacy Alarm")
        #expect(decoded.updatedAt == nil)
        #expect(decoded.safeUpdatedAt == Date.distantPast)
        #expect(decoded.voiceRate == 0.50)
        #expect(decoded.voicePitch == 1.0)
        #expect(decoded.customSoundPath == nil)
    }
    
    @Test func testOldAlarmsPreservedAcrossAppUpdate() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("MacAlarmUpgrade-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        
        let oldId = UUID()
        let v1Json = """
        [
            {
                "id": "\(oldId.uuidString)",
                "title": "User's Existing 6 AM Alarm",
                "description": "Must not be deleted on app update",
                "hour": 6,
                "minute": 0,
                "repeatDays": [2, 3, 4, 5, 6],
                "isEnabled": true,
                "soundType": "twin_bell",
                "singVoiceEnabled": true,
                "volumeBlast": true,
                "challengeType": "math_challenge",
                "snoozeMinutes": 5,
                "isSnoozed": false
            }
        ]
        """.data(using: .utf8)!
        
        try v1Json.write(to: dir.appendingPathComponent("alarms.json"), options: .atomic)
        
        let upgradedStore = AlarmStore(storageDirectory: dir, enableCloudSync: false)
        #expect(upgradedStore.alarms.count == 1)
        #expect(upgradedStore.alarms.first?.id == oldId)
        #expect(upgradedStore.alarms.first?.title == "User's Existing 6 AM Alarm")
        #expect(upgradedStore.alarms.first?.updatedAt != nil)
    }
    
    @Test func testSpokenAnnouncementReadsCurrentTimeEvenAfterSnoozing() {
        let alarm = AlarmItem(
            title: "Morning Standup",
            description: "Join the team call",
            hour: 7,
            minute: 30,
            sarcasticSnoozeEnabled: true
        )
        
        // Simulate snoozed trigger 9 minutes later at 7:39 AM
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 11
        comps.day = 3
        comps.hour = 7
        comps.minute = 39
        let snoozedTriggerDate = Calendar.current.date(from: comps)!
        let expectedSpokenTime = AudioEngine.currentSpokenTimeString(for: snoozedTriggerDate)
        
        let cycle1Msg = AudioEngine.buildAnnouncementMessage(for: alarm, cycleCount: 1, currentDate: snoozedTriggerDate)
        let cycle2Msg = AudioEngine.buildAnnouncementMessage(for: alarm, cycleCount: 2, currentDate: snoozedTriggerDate)
        let cycle3Msg = AudioEngine.buildAnnouncementMessage(for: alarm, cycleCount: 3, currentDate: snoozedTriggerDate)
        
        #expect(cycle1Msg.contains(expectedSpokenTime))
        #expect(!cycle1Msg.contains(alarm.formattedTime))
        #expect(cycle2Msg.contains(expectedSpokenTime))
        #expect(cycle3Msg.contains(expectedSpokenTime))
    }
    
    @Test func testSarcasticOverdueAnnouncementTemplates() {
        #expect(!AnnouncementTemplates.sarcasticOverdueTemplates.isEmpty)
        
        let alarm = AlarmItem(
            title: "Gym Session",
            description: "Do 50 pushups",
            hour: 7,
            minute: 0,
            snoozeCount: 2,
            sarcasticSnoozeEnabled: true
        )
        
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 11
        comps.day = 3
        comps.hour = 7
        comps.minute = 18
        let overdueDate = Calendar.current.date(from: comps)!
        
        #expect(alarm.overdueMinutes(from: overdueDate) == 18)
        
        let msg = AudioEngine.buildAnnouncementMessage(for: alarm, cycleCount: 1, currentDate: overdueDate)
        #expect(msg.contains("Gym Session"))
        #expect(msg.contains("18"))
    }
    
    @Test func testCustomizableVoiceOptionsAndPersistence() throws {
        let voices = AudioEngine.availableVoiceOptions()
        #expect(!voices.isEmpty)
        
        let maleVoice = AudioEngine.resolveVoice(identifier: "preset:male")
        let femaleVoice = AudioEngine.resolveVoice(identifier: "preset:female")
        #expect(maleVoice != nil)
        #expect(femaleVoice != nil)
        
        let alarm = AlarmItem(
            title: "Custom Voice Alarm",
            hour: 8,
            minute: 0,
            singVoiceEnabled: true,
            voiceIdentifier: maleVoice?.identifier,
            voiceRate: 0.46,
            voicePitch: 0.90
        )
        
        let encoded = try JSONEncoder().encode(alarm)
        let decoded = try JSONDecoder().decode(AlarmItem.self, from: encoded)
        #expect(decoded.voiceIdentifier == maleVoice?.identifier)
        #expect(abs(decoded.voiceRate - 0.46) < 0.001)
        #expect(abs(decoded.voicePitch - 0.90) < 0.001)
    }
    
    @Test func testCustomAudioRingerSupport() throws {
        let alarm = AlarmItem(
            title: "Custom Song Alarm",
            hour: 9,
            minute: 15,
            soundType: .customAudio,
            customSoundPath: "/tmp/my_wake_up_song.mp3",
            customSoundName: "my_wake_up_song.mp3"
        )
        
        #expect(alarm.effectiveSoundDisplayName == "my_wake_up_song.mp3")
        
        let encoded = try JSONEncoder().encode(alarm)
        let decoded = try JSONDecoder().decode(AlarmItem.self, from: encoded)
        #expect(decoded.soundType == .customAudio)
        #expect(decoded.customSoundPath == "/tmp/my_wake_up_song.mp3")
        #expect(decoded.customSoundName == "my_wake_up_song.mp3")
    }
    
    @Test func testRemoteMergeKeepsNewerRemoteUpdates() {
        let (store, dir) = makeIsolatedTestStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        
        let alarmId = UUID()
        let oldDate = Date().addingTimeInterval(-3600)
        let newDate = Date()
        
        let localAlarm = AlarmItem(
            id: alarmId,
            title: "Old Local Title",
            hour: 7,
            minute: 0,
            updatedAt: oldDate
        )
        store.alarms = [localAlarm]
        
        let remoteAlarm = AlarmItem(
            id: alarmId,
            title: "New Remote Title",
            hour: 7,
            minute: 30,
            updatedAt: newDate
        )
        
        store.mergeRemoteAlarms([remoteAlarm], remoteLastUpdated: newDate, remoteDeviceId: "remote-device")
        
        #expect(store.alarms.count == 1)
        #expect(store.alarms.first?.title == "New Remote Title")
        #expect(store.alarms.first?.minute == 30)
    }
    
    @Test func testRemoteMergePreservesNewerLocalOfflineEdits() {
        let (store, dir) = makeIsolatedTestStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        
        let alarmId = UUID()
        let oldDate = Date().addingTimeInterval(-3600)
        let newDate = Date()
        
        let localAlarm = AlarmItem(
            id: alarmId,
            title: "New Local Offline Edit",
            hour: 7,
            minute: 45,
            updatedAt: newDate
        )
        store.alarms = [localAlarm]
        
        let remoteAlarm = AlarmItem(
            id: alarmId,
            title: "Stale Remote Title",
            hour: 7,
            minute: 0,
            updatedAt: oldDate
        )
        
        store.mergeRemoteAlarms([remoteAlarm], remoteLastUpdated: oldDate, remoteDeviceId: "remote-device")
        
        #expect(store.alarms.count == 1)
        #expect(store.alarms.first?.title == "New Local Offline Edit")
        #expect(store.alarms.first?.minute == 45)
    }
    
    @Test func testRemoteMergeAppliesTombstoneDeletions() {
        let (store, dir) = makeIsolatedTestStore()
        defer { try? FileManager.default.removeItem(at: dir) }
        
        let deletedId = UUID()
        let creationDate = Date().addingTimeInterval(-7200)
        let deletionDate = Date().addingTimeInterval(-3600).timeIntervalSince1970
        
        let alarm = AlarmItem(
            id: deletedId,
            title: "Alarm To Be Deleted",
            hour: 6,
            minute: 0,
            updatedAt: creationDate
        )
        store.alarms = [alarm]
        
        store.mergeRemoteAlarms(
            [],
            remoteLastUpdated: Date(),
            remoteDeviceId: "remote-device",
            remoteDeletedIds: [deletedId.uuidString: deletionDate]
        )
        
        #expect(store.alarms.isEmpty)
        #expect(store.deletedAlarmIds[deletedId.uuidString] == deletionDate)
    }
}
