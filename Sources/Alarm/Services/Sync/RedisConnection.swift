import Foundation
import Network

struct RedisConfig: Equatable, Sendable {
    var host = "127.0.0.1"
    var port = 6379
    var username = ""
    var password = ""
    var useTLS = false
}

enum RedisError: LocalizedError {
    case server(String)
    case closed
    case timedOut
    case unreadableData
    
    var errorDescription: String? {
        switch self {
        case .server(let message): return message
        case .closed: return "The server closed the connection"
        case .timedOut: return "The server took too long to answer"
        case .unreadableData: return "The data on the server can't be read"
        }
    }
}

/// One connection to a Redis server. Cancelling the task that uses it closes it.
actor RedisConnection {
    private let connection: NWConnection
    private var parser = RESPParser()
    
    private init(_ config: RedisConfig) {
        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = 6
        // Notices connections that died silently, e.g. while the Mac slept.
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 30
        let port = UInt16(exactly: config.port).flatMap(NWEndpoint.Port.init(rawValue:)) ?? 6379
        connection = NWConnection(
            host: NWEndpoint.Host(config.host),
            port: port,
            using: NWParameters(tls: config.useTLS ? NWProtocolTLS.Options() : nil, tcp: tcp)
        )
    }
    
    /// Connects, authenticates if needed, runs `body` and always closes the connection.
    static func with<Result: Sendable>(
        _ config: RedisConfig,
        _ body: @Sendable (RedisConnection) async throws -> Result
    ) async throws -> Result {
        let redis = RedisConnection(config)
        return try await withTaskCancellationHandler {
            defer { redis.connection.cancel() }
            try await redis.open()
            if !config.password.isEmpty {
                let credentials = config.username.isEmpty ? [config.password] : [config.username, config.password]
                _ = try await redis.run(["AUTH"] + credentials)
            }
            return try await body(redis)
        } onCancel: {
            redis.connection.cancel()
        }
    }
    
    /// Sends a command and waits for its reply, throwing if the server reports an error.
    func run(_ command: [String]) async throws -> RESPValue {
        try await send(command)
        return try await nextReply()
    }
    
    func nextReply() async throws -> RESPValue {
        while true {
            if let reply = try parser.next() {
                if case .error(let message) = reply { throw RedisError.server(message) }
                return reply
            }
            parser.append(try await receive())
        }
    }
    
    private func open() async throws {
        let connection = self.connection
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let once = OneShot(continuation)
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: once.resume(with: .success(()))
                // `waiting` means unreachable for now; the caller retries on its own schedule.
                case .failed(let error), .waiting(let error): once.resume(with: .failure(error))
                case .cancelled: once.resume(with: .failure(CancellationError()))
                default: break
                }
            }
            connection.start(queue: .global(qos: .utility))
            // Cancelled before it started: the state handler may never be called.
            if Task.isCancelled {
                connection.cancel()
                once.resume(with: .failure(CancellationError()))
            }
        }
    }
    
    private func send(_ command: [String]) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            connection.send(content: RESPValue.command(command), completion: .contentProcessed { error in
                continuation.resume(with: error.map { .failure($0) } ?? .success(()))
            })
        }
    }
    
    private func receive() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, error in
                if let data, !data.isEmpty {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: error ?? RedisError.closed)
                }
            }
        }
    }
}

/// Resumes a continuation at most once, for callbacks that can fire repeatedly.
private final class OneShot: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, any Error>?
    
    init(_ continuation: CheckedContinuation<Void, any Error>) {
        self.continuation = continuation
    }
    
    func resume(with result: Result<Void, any Error>) {
        let pending = lock.withLock {
            defer { continuation = nil }
            return continuation
        }
        pending?.resume(with: result)
    }
}

func withTimeout<Result: Sendable>(
    _ duration: Duration,
    _ work: @escaping @Sendable () async throws -> Result
) async throws -> Result {
    try await withThrowingTaskGroup(of: Result.self) { group in
        group.addTask { try await work() }
        group.addTask {
            try await Task.sleep(for: duration)
            throw RedisError.timedOut
        }
        defer { group.cancelAll() }
        return try await group.next()!
    }
}
