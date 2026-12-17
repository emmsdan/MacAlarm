import Foundation

/// A reply in the Redis serialization protocol.
enum RESPValue: Equatable, Sendable {
    case simple(String)
    case error(String)
    case integer(Int)
    case bulk(Data?)
    case array([RESPValue])
    
    static func command(_ arguments: [String]) -> Data {
        var data = Data("*\(arguments.count)\r\n".utf8)
        for argument in arguments {
            data.append(Data("$\(argument.utf8.count)\r\n\(argument)\r\n".utf8))
        }
        return data
    }
}

/// Incremental parser: feed it bytes as they arrive, take out complete replies.
struct RESPParser {
    struct Malformed: Error {}
    
    private static let maximumLength = 64 * 1024 * 1024
    private static let maximumDepth = 8
    private var buffer = Data()
    
    mutating func append(_ data: Data) {
        buffer.append(data)
    }
    
    /// The next complete reply, or `nil` if more bytes are needed.
    mutating func next() throws -> RESPValue? {
        var cursor = buffer.startIndex
        guard let value = try parse(&cursor, depth: 0) else {
            if buffer.count > Self.maximumLength { throw Malformed() }
            return nil
        }
        buffer = Data(buffer[cursor...])
        return value
    }
    
    private func parse(_ cursor: inout Data.Index, depth: Int) throws -> RESPValue? {
        guard depth < Self.maximumDepth else { throw Malformed() }
        guard let end = buffer[cursor...].range(of: Data("\r\n".utf8)) else { return nil }
        guard end.lowerBound > cursor else { throw Malformed() }
        let kind = buffer[cursor]
        let text = String(decoding: buffer[(cursor + 1)..<end.lowerBound], as: UTF8.self)
        cursor = end.upperBound
        
        switch kind {
        case UInt8(ascii: "+"): return .simple(text)
        case UInt8(ascii: "-"): return .error(text)
        case UInt8(ascii: ":"):
            guard let number = Int(text) else { throw Malformed() }
            return .integer(number)
        case UInt8(ascii: "$"):
            guard let length = Int(text), length <= Self.maximumLength else { throw Malformed() }
            guard length >= 0 else { return .bulk(nil) }
            guard buffer.endIndex - cursor >= length + 2 else { return nil }
            let payload = Data(buffer[cursor..<(cursor + length)])
            cursor += length + 2
            return .bulk(payload)
        case UInt8(ascii: "*"):
            guard let count = Int(text), count <= 1024 else { throw Malformed() }
            var items: [RESPValue] = []
            while items.count < count {
                guard let item = try parse(&cursor, depth: depth + 1) else { return nil }
                items.append(item)
            }
            return .array(items)
        default:
            throw Malformed()
        }
    }
}
