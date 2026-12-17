import Foundation

public enum SyncStatus: Equatable, Sendable {
    case off
    case connecting
    case synced(Date)
    case failed(String)
}

/// Keeps alarms in step with the user's other devices.
///
/// The server holds the full list. Every cycle reads it, merges it and writes back only if this Mac
/// has something new. Cycles run when an alarm changes, when another device announces a change over
/// pub/sub, and now and then as a safety net.
@MainActor
public final class RedisSyncService: ObservableObject, AlarmSyncing {
    public static let shared = RedisSyncService(store: .shared)
    
    @Published public private(set) var settings: SyncSettings
    @Published public private(set) var status: SyncStatus = .off
    
    private let store: AlarmStore
    private let directory: URL
    private let deviceId: String
    private let environment: [String: String]
    
    private var outbox: [SyncMessage] = []
    private var needsCycle = false
    private var cycleTask: Task<Void, Never>?
    private var listenTask: Task<Void, Never>?
    private var nextCycle: Task<Void, Never>?
    private var failures = 0
    private var isListening = false
    
    private static let settingsKey = "com.alarm.syncSettings"
    private static let deviceIdKey = "com.alarm.syncDeviceId"
    
    /// - Parameter directory: `nil` uses the app's real storage, including its UserDefaults copies.
    init(store: AlarmStore, directory: URL? = nil, environment: [String: String]? = nil) {
        self.store = store
        self.directory = directory ?? AlarmPersistence.defaultDirectory
        self.environment = environment ?? SyncEnvironment.values
        let defaults = directory == nil ? UserDefaults.standard : nil
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
        
        let idFile = self.directory.appendingPathComponent("device_id.txt")
        let savedId = (try? String(contentsOf: idFile, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        deviceId = [savedId, defaults?.string(forKey: Self.deviceIdKey)].compactMap { $0 }.first { !$0.isEmpty } ?? UUID().uuidString
        if deviceId != savedId { try? deviceId.write(to: idFile, atomically: true, encoding: .utf8) }
        
        let savedSettings = [
            try? Data(contentsOf: self.directory.appendingPathComponent("sync_settings.json")),
            defaults?.data(forKey: Self.settingsKey),
        ]
        settings = savedSettings.lazy
            .compactMap { $0.flatMap { try? JSONDecoder().decode(SyncSettings.self, from: $0) } }
            .first ?? SyncSettings()
    }
    
    private var isEnabled: Bool {
        settings.isEnabled && !settings.email.trimmingCharacters(in: .whitespaces).isEmpty
    }
    
    private var config: RedisConfig { SyncEnvironment.config(for: settings, values: environment) }
    
    public var serverDescription: String { "\(config.host):\(config.port)" }
    
    // MARK: - Lifecycle
    
    public func start() {
        store.sync = self
        restart()
    }
    
    public func updateSettings(_ newSettings: SyncSettings) {
        if newSettings.activeDataKey != settings.activeDataKey { outbox = [] }
        settings = newSettings
        if let data = try? JSONEncoder().encode(newSettings) {
            try? data.write(to: directory.appendingPathComponent("sync_settings.json"), options: .atomic)
            if directory == AlarmPersistence.defaultDirectory {
                UserDefaults.standard.set(data, forKey: Self.settingsKey)
            }
        }
        restart()
    }
    
    private func restart() {
        stop()
        guard isEnabled else { return }
        status = .connecting
        listenTask = Task { [weak self] in await self?.keepListening() }
        syncNow()
    }
    
    public func stop() {
        [cycleTask, listenTask, nextCycle].forEach { $0?.cancel() }
        cycleTask = nil
        listenTask = nil
        nextCycle = nil
        failures = 0
        isListening = false
        status = .off
    }
    
    // MARK: - Local changes
    
    public func localChange(_ action: SyncAction, alarm: AlarmItem?) {
        guard isEnabled else { return }
        outbox.append(SyncMessage(senderDeviceId: deviceId, email: settings.email, action: action, alarm: alarm))
        syncNow()
    }
    
    /// Runs a cycle now, or right after the one in progress.
    public func syncNow() {
        guard isEnabled else { return }
        needsCycle = true
        guard cycleTask == nil else { return }
        nextCycle?.cancel()
        cycleTask = Task { [weak self] in
            while let self, self.needsCycle, !Task.isCancelled {
                self.needsCycle = false
                await self.runCycle()
            }
            // A cancelled task was already replaced by `stop()`.
            if !Task.isCancelled { self?.cycleTask = nil }
        }
    }
    
    // MARK: - Sync cycle
    
    private func runCycle() async {
        let config = config, key = settings.activeDataKey, channel = settings.activeChannel
        do {
            try await withTimeout(.seconds(10)) {
                try await RedisConnection.with(config) { redis in
                    let reply = try await redis.run(["GET", key])
                    guard case .bulk(let data) = reply else { throw RedisError.unreadableData }
                    
                    // Merged and written back over the same connection, to keep the window in which
                    // another device's write could be lost as short as possible.
                    guard let update = try await self.merge(data) else { return }
                    _ = try await redis.run(["SET", key, update.container])
                    for message in update.messages {
                        _ = try await redis.run(["PUBLISH", channel, message])
                    }
                    await self.delivered(update.ids)
                }
            }
            guard !Task.isCancelled else { return }
            failures = 0
            status = .synced(Date())
            // Pub/sub delivers changes as they happen; without it, look more often.
            scheduleCycle(after: isListening ? 300 : 30)
        } catch {
            guard !Task.isCancelled else { return }
            failures += 1
            status = .failed(error.localizedDescription)
            scheduleCycle(after: Self.backoff(failures))
        }
    }
    
    private struct Update: Sendable {
        let container: String
        let messages: [String]
        let ids: Set<String>
    }
    
    /// Takes in the server's data. Returns what to send back, or `nil` if it's already up to date.
    private func merge(_ data: Data?) throws -> Update? {
        try Task.checkCancellation()
        var localAhead = true
        if let data {
            let decoder = JSONDecoder()
            if let remote = try? decoder.decode(RemoteSyncContainer.self, from: data) {
                localAhead = store.mergeRemoteAlarms(remote.alarms, deletedIds: remote.deletedAlarmIds ?? [:])
            } else if let legacy = try? decoder.decode([AlarmItem].self, from: data) {
                localAhead = store.mergeRemoteAlarms(legacy)
            } else {
                throw RedisError.unreadableData
            }
        }
        guard localAhead || !outbox.isEmpty else { return nil }
        
        let container = RemoteSyncContainer(
            deviceId: deviceId, email: settings.email, alarms: store.alarms, deletedAlarmIds: store.deletedAlarmIds
        )
        let messages = outbox.isEmpty
            ? [SyncMessage(senderDeviceId: deviceId, email: settings.email, action: .syncAll, alarms: store.alarms)]
            : outbox
        return Update(
            container: try Self.json(container),
            messages: try messages.map(Self.json),
            ids: Set(messages.map(\.eventId))
        )
    }
    
    private func delivered(_ ids: Set<String>) {
        outbox.removeAll { ids.contains($0.eventId) }
    }
    
    private static func json(_ value: some Encodable) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }
    
    private func scheduleCycle(after seconds: Double) {
        nextCycle?.cancel()
        nextCycle = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds), tolerance: .seconds(seconds / 10))
            if !Task.isCancelled { self?.syncNow() }
        }
    }
    
    private static func backoff(_ failures: Int) -> Double {
        min(10 * pow(1.5, Double(failures)), 300)
    }
    
    // MARK: - Announcements from other devices
    
    private func keepListening() async {
        var attempts = 0
        while !Task.isCancelled {
            let config = config, channel = settings.activeChannel
            try? await RedisConnection.with(config) { redis in
                _ = try await withTimeout(.seconds(10)) { try await redis.run(["SUBSCRIBE", channel]) }
                await self.setListening(true)
                while true {
                    let reply = try await redis.nextReply()
                    if case .array(let parts) = reply, parts.count == 3, parts[0] == .bulk(Data("message".utf8)),
                       case .bulk(let payload?) = parts[2] {
                        await self.receive(payload)
                    }
                }
            }
            guard !Task.isCancelled else { return }
            attempts = isListening ? 0 : attempts + 1
            setListening(false)
            try? await Task.sleep(for: .seconds(Self.backoff(attempts)))
        }
    }
    
    private func setListening(_ listening: Bool) {
        guard !Task.isCancelled, listening != isListening else { return }
        isListening = listening
        // Catches up on whatever was announced while nobody was listening.
        if listening { syncNow() }
    }
    
    func receive(_ payload: Data) {
        guard let message = try? JSONDecoder().decode(SyncMessage.self, from: payload), message.senderDeviceId != deviceId else { return }
        switch message.action {
        case .syncAll:
            syncNow()
        case .upsertAlarm, .remoteDismiss, .remoteSnooze:
            if let alarm = message.alarm { store.applyRemote([alarm]) }
        case .deleteAlarm:
            if let alarm = message.alarm {
                store.applyRemote([], deletedIds: [alarm.id.uuidString: message.timestamp])
            }
        case .remoteTrigger:
            break // Never sent by any version; a remote party must not be able to set alarms off.
        }
    }
}
