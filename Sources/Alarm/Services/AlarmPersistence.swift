import Foundation

/// Reads and writes the alarm files, falling back to backups so an update never loses alarms.
struct AlarmPersistence {
    enum LoadResult {
        case loaded([AlarmItem])
        /// Nothing was ever saved: first launch.
        case firstLaunch
        /// A file exists but nothing in it, or in any backup, could be read.
        case unreadable
    }
    
    private let directory: URL
    private let usesSharedFallbacks: Bool
    private let defaultsBackupKey = "com.alarm.macapp.alarmsBackup"
    
    private var alarmsURL: URL { directory.appendingPathComponent("alarms.json") }
    private var backupURL: URL { directory.appendingPathComponent("alarms.backup.json") }
    private var deletedURL: URL { directory.appendingPathComponent("deleted_alarms.json") }
    
    static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appendingPathComponent("com.alarm.macapp", isDirectory: true)
    }
    
    /// - Parameter directory: `nil` uses the app's real storage, including its legacy locations.
    init(directory: URL?) {
        self.directory = directory ?? Self.defaultDirectory
        self.usesSharedFallbacks = directory == nil
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }
    
    // MARK: - Alarms
    
    func loadAlarms(deletedIds: [String: TimeInterval]) -> LoadResult {
        let fileExists = FileManager.default.fileExists(atPath: alarmsURL.path)
        var alarms: [AlarmItem]?
        
        if let data = try? Data(contentsOf: alarmsURL), !data.isEmpty {
            alarms = Self.decodeAlarms(from: data)
            if alarms == nil {
                try? data.write(to: directory.appendingPathComponent("alarms.corrupted.json"), options: .atomic)
            }
        }
        if alarms?.isEmpty ?? true, let backup = loadBackup(deletedIds: deletedIds) {
            alarms = backup
        }
        if alarms == nil, usesSharedFallbacks {
            alarms = loadLegacy()
        }
        
        guard var alarms else { return fileExists ? .unreadable : .firstLaunch }
        
        // Very old files have no `updatedAt`; without one, sync would treat them as older than anything.
        let modified = try? FileManager.default.attributesOfItem(atPath: alarmsURL.path)[.modificationDate] as? Date
        for index in alarms.indices where alarms[index].updatedAt == nil {
            alarms[index].updatedAt = modified ?? Date()
        }
        for index in alarms.indices { alarms[index].lacksNewerSettings = false }
        return .loaded(alarms)
    }
    
    func save(_ alarms: [AlarmItem]) {
        do {
            let data = try JSONEncoder().encode(alarms)
            try data.write(to: alarmsURL, options: .atomic)
            try data.write(to: backupURL, options: .atomic)
            if usesSharedFallbacks {
                UserDefaults.standard.set(data, forKey: defaultsBackupKey)
            }
        } catch {
            NSLog("MacAlarm: failed to save alarms: \(error)")
        }
    }
    
    private func loadBackup(deletedIds: [String: TimeInterval]) -> [AlarmItem]? {
        let sources = [
            try? Data(contentsOf: backupURL),
            usesSharedFallbacks ? UserDefaults.standard.data(forKey: defaultsBackupKey) : nil,
        ]
        for case let data? in sources {
            if let alarms = Self.decodeAlarms(from: data), !alarms.isEmpty {
                let alive = alarms.filter { deletedIds[$0.id.uuidString] == nil }
                return alive.isEmpty ? nil : alive
            }
        }
        return nil
    }
    
    private func loadLegacy() -> [AlarmItem]? {
        ["MacAlarm Now", "MacAlarm", "com.hexify.macalarmnow", "com.hexify.realalarm"].lazy
            .map { URL.applicationSupportDirectory.appendingPathComponent($0).appendingPathComponent("alarms.json") }
            .compactMap { try? Data(contentsOf: $0) }
            .compactMap(Self.decodeAlarms(from:))
            .first { !$0.isEmpty }
    }
    
    /// Skips entries that can't be read instead of giving up on the whole list.
    static func decodeAlarms(from data: Data) -> [AlarmItem]? {
        struct Lossy: Decodable {
            let alarm: AlarmItem?
            init(from decoder: Decoder) { alarm = try? AlarmItem(from: decoder) }
        }
        guard let entries = try? JSONDecoder().decode([Lossy].self, from: data) else { return nil }
        let alarms = entries.compactMap(\.alarm)
        return alarms.isEmpty && !entries.isEmpty ? nil : alarms
    }
    
    // MARK: - Deletions
    
    /// Deletions are remembered for 30 days so other devices don't bring the alarm back.
    func loadDeletedIds() -> [String: TimeInterval] {
        guard let data = try? Data(contentsOf: deletedURL),
              let ids = try? JSONDecoder().decode([String: TimeInterval].self, from: data) else { return [:] }
        let cutoff = Date().addingTimeInterval(-30 * 24 * 3600).timeIntervalSince1970
        return ids.filter { $0.value > cutoff }
    }
    
    func saveDeletedIds(_ ids: [String: TimeInterval]) {
        do {
            try JSONEncoder().encode(ids).write(to: deletedURL, options: .atomic)
        } catch {
            NSLog("MacAlarm: failed to save deleted alarms: \(error)")
        }
    }
}
