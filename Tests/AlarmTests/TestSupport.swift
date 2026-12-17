import Foundation
import Network
@testable import Alarm

func date(_ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
    // November 2026: the 2nd is a Monday.
    Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute, second: second))!
}

@MainActor
final class FakePresenter: AlarmPresenting {
    var started: [String] = []
    var stops = 0
    func start(_ alarm: AlarmItem) { started.append(alarm.title) }
    func stop() { stops += 1 }
}

/// An isolated, empty store whose clock the test moves by hand.
@MainActor
final class Bench {
    var now: Date
    let presenter = FakePresenter()
    let directory: URL
    private(set) var store: AlarmStore!
    
    init(at now: Date) {
        self.now = now
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("MacAlarmBench-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? Data("[]".utf8).write(to: directory.appendingPathComponent("alarms.json"))
        store = AlarmStore(storageDirectory: directory, presenter: presenter, clock: { [unowned self] in self.now })
    }
    
    deinit { try? FileManager.default.removeItem(at: directory) }
    
    func advance(to date: Date) {
        now = date
        store.checkAlarms()
    }
}

/// Just enough Redis, over a real socket: AUTH, GET, SET, PUBLISH, SUBSCRIBE.
final class FakeRedis: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "fake-redis")
    private let password: String
    private var values: [String: Data] = [:]
    private var subscribers: [(channel: String, connection: NWConnection)] = []
    
    init(password: String) throws {
        self.password = password
        listener = try NWListener(using: .tcp, on: .any)
    }
    
    func start() async -> Int {
        await withCheckedContinuation { continuation in
            listener.newConnectionHandler = { [self] connection in
                connection.start(queue: queue)
                serve(connection, parser: RESPParser(), isAuthorized: false)
            }
            listener.stateUpdateHandler = { [listener] state in
                if case .ready = state {
                    listener.stateUpdateHandler = nil
                    continuation.resume(returning: Int(listener.port!.rawValue))
                }
            }
            listener.start(queue: queue)
        }
    }
    
    func stop() { listener.cancel() }
    func value(_ key: String) -> Data? { queue.sync { values[key] } }
    
    private func serve(_ connection: NWConnection, parser: RESPParser, isAuthorized: Bool) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [self] data, _, _, error in
            guard let data, error == nil else { return }
            var parser = parser, isAuthorized = isAuthorized
            parser.append(data)
            while let command = try? parser.next(), case .array(let parts) = command {
                let words = parts.map { part -> String in
                    if case .bulk(let data?) = part { return String(decoding: data, as: UTF8.self) }
                    return ""
                }
                let reply = answer(words, connection, &isAuthorized)
                // Split in two, as a slow network would.
                let middle = reply.count / 2
                connection.send(content: reply.prefix(middle), completion: .idempotent)
                connection.send(content: reply.suffix(from: reply.startIndex + middle), completion: .idempotent)
            }
            serve(connection, parser: parser, isAuthorized: isAuthorized)
        }
    }
    
    private func answer(_ words: [String], _ connection: NWConnection, _ isAuthorized: inout Bool) -> Data {
        if words[0] == "AUTH" {
            isAuthorized = words.last == password
            return Data((isAuthorized ? "+OK\r\n" : "-WRONGPASS invalid password\r\n").utf8)
        }
        guard isAuthorized else { return Data("-NOAUTH Authentication required.\r\n".utf8) }
        switch words[0] {
        case "GET":
            guard let value = values[words[1]] else { return Data("$-1\r\n".utf8) }
            return Data("$\(value.count)\r\n".utf8) + value + Data("\r\n".utf8)
        case "SET":
            values[words[1]] = Data(words[2].utf8)
            return Data("+OK\r\n".utf8)
        case "SUBSCRIBE":
            subscribers.append((words[1], connection))
            return Data("*3\r\n$9\r\nsubscribe\r\n$\(words[1].utf8.count)\r\n\(words[1])\r\n:1\r\n".utf8)
        case "PUBLISH":
            for subscriber in subscribers where subscriber.channel == words[1] {
                subscriber.connection.send(content: RESPValue.command(["message", words[1], words[2]]), completion: .idempotent)
            }
            return Data(":1\r\n".utf8)
        default:
            return Data("-ERR unknown command\r\n".utf8)
        }
    }
}
