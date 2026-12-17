import Foundation
import Testing
@testable import Alarm

@Suite("Redis protocol")
struct RESPTests {
    @Test func parsesRepliesArrivingByteByByte() throws {
        var parser = RESPParser()
        var replies: [RESPValue] = []
        // A payload holding line breaks and accents used to break the old text splitting.
        let payload = "olá\r\n$5\r\nmessage\r\n"
        let wire = Data("+OK\r\n$-1\r\n".utf8) + RESPValue.command(["message", "channel", payload]) + Data(":42\r\n".utf8)
        for byte in wire {
            parser.append(Data([byte]))
            while let reply = try parser.next() { replies.append(reply) }
        }
        #expect(replies == [
            .simple("OK"), .bulk(nil),
            .array([.bulk(Data("message".utf8)), .bulk(Data("channel".utf8)), .bulk(Data(payload.utf8))]),
            .integer(42),
        ])
    }
    
    @Test func rejectsGarbage() {
        for garbage in ["HTTP/1.1 400\r\n", "\r\n", "$999999999999\r\n", "*99999999\r\n", String(repeating: "*1\r\n", count: 50)] {
            var parser = RESPParser()
            parser.append(Data(garbage.utf8))
            #expect(throws: RESPParser.Malformed.self) { try parser.next() }
        }
    }
    
    @Test func readsServerSettings() {
        let url = SyncEnvironment.config(for: SyncSettings(), values: ["REDIS_URL": "rediss://me:secret@example.com"])
        #expect(url == RedisConfig(host: "example.com", port: 6380, username: "me", password: "secret", useTLS: true))
        let values = SyncEnvironment.parse("# note\nREDIS_HOST = 'h'\nREDIS_PORT=7000\nOTHER_SECRET=x")
        #expect(values == ["REDIS_HOST": "h", "REDIS_PORT": "7000"])
    }
}

@MainActor
@Suite("Sync between devices", .serialized)
struct SyncTests {
    private func device(_ bench: Bench, port: Int, password: String = "secret") -> RedisSyncService {
        let service = RedisSyncService(store: bench.store, directory: bench.directory, environment: [
            "REDIS_HOST": "127.0.0.1", "REDIS_PORT": "\(port)", "REDIS_PASSWORD": password,
        ])
        service.start()
        service.updateSettings(SyncSettings(isEnabled: true, email: "a@b.co"))
        return service
    }
    
    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<250 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }
    
    @Test func changesReachTheOtherDevice() async throws {
        let redis = try FakeRedis(password: "secret")
        let port = await redis.start()
        defer { redis.stop() }
        let (a, b) = (Bench(at: Date()), Bench(at: Date()))
        a.store.addAlarm(AlarmItem(title: "Offline", hour: 3, minute: 0))
        
        let syncA = device(a, port: port)
        defer { syncA.stop() }
        #expect(await eventually { redis.value("macalarm:data:a_at_b_co:alarms") != nil })
        let syncB = device(b, port: port)
        defer { syncB.stop() }
        #expect(await eventually { b.store.alarms.map(\.title) == ["Offline"] })
        
        b.now = Date()
        b.store.addAlarm(AlarmItem(title: "From B", hour: 4, minute: 0))
        #expect(await eventually { a.store.alarms.map(\.title) == ["Offline", "From B"] })
        
        a.now = Date()
        a.store.deleteAlarm(id: a.store.alarms[0].id)
        #expect(await eventually { b.store.alarms.map(\.title) == ["From B"] })
    }
    
    @Test func wrongPasswordIsReported() async throws {
        let redis = try FakeRedis(password: "secret")
        let port = await redis.start()
        defer { redis.stop() }
        let bench = Bench(at: Date())
        let sync = device(bench, port: port, password: "nope")
        defer { sync.stop() }
        #expect(await eventually { sync.status == .failed("WRONGPASS invalid password") })
    }
    
    @Test func unreachableServerIsReported() async {
        let bench = Bench(at: Date())
        let sync = device(bench, port: 1)
        defer { sync.stop() }
        #expect(await eventually { if case .failed = sync.status { return true } else { return false } })
    }
}
