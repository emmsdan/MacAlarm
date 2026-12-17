import Foundation

/// Server settings from environment variables or a `.env` file, read once per launch.
enum SyncEnvironment {
    static let values: [String: String] = {
        var values = ProcessInfo.processInfo.environment.filter { $0.key.hasPrefix("REDIS_") }
        // Only the first file with Redis settings counts: mixing files could send one server's
        // password, or the alarms, to another.
        let file = envFiles.lazy
            .compactMap { try? String(contentsOf: $0, encoding: .utf8) }
            .map(parse)
            .first { !$0.isEmpty }
        values.merge(file ?? [:]) { environment, _ in environment }
        return values
    }()
    
    private static var envFiles: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            Bundle.main.resourceURL?.appendingPathComponent(".env"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".env"),
            home.appendingPathComponent(".macalarm.env"),
            home.appendingPathComponent(".env"),
            URL.applicationSupportDirectory.appendingPathComponent("MacAlarm Now/.env"),
            AlarmPersistence.defaultDirectory.appendingPathComponent(".env"),
        ].compactMap { $0 }
    }
    
    static func parse(_ content: String) -> [String: String] {
        var values: [String: String] = [:]
        for line in content.components(separatedBy: .newlines) {
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, parts[0].hasPrefix("REDIS_") else { continue }
            values[parts[0]] = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        }
        return values
    }
    
    static func config(for settings: SyncSettings, values: [String: String] = values) -> RedisConfig {
        if let raw = values["REDIS_URL"], let url = URLComponents(string: raw), let host = url.host, !host.isEmpty {
            let useTLS = url.scheme?.lowercased() == "rediss"
            var config = RedisConfig(host: host, port: url.port ?? (useTLS ? 6380 : 6379), useTLS: useTLS)
            // `redis://secret@host` carries only a password.
            if let password = url.password, !password.isEmpty {
                config.username = url.user ?? ""
                config.password = password
            } else {
                config.password = url.user ?? ""
            }
            return config
        }
        
        let useTLS = settings.customUseTLS ?? ["1", "true"].contains(values["REDIS_TLS"]?.lowercased() ?? "")
        return RedisConfig(
            host: settings.customHost ?? values["REDIS_HOST"] ?? "127.0.0.1",
            port: settings.customPort ?? values["REDIS_PORT"].flatMap(Int.init) ?? (useTLS ? 6380 : 6379),
            password: settings.customPassword ?? values["REDIS_PASSWORD"] ?? "",
            useTLS: useTLS
        )
    }
}
