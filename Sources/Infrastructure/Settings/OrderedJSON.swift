import Foundation

/// A JSON value that keeps object keys in their original order and numbers in their original spelling,
/// so a settings file the user wrote by hand changes only where the island changes it.
public indirect enum OrderedJSON: Equatable, Sendable {
    case object([Member])
    case array([OrderedJSON])
    case string(String)
    /// The number exactly as written in the source text.
    case number(String)
    case bool(Bool)
    case null

    public struct Member: Equatable, Sendable {
        public var key: String
        public var value: OrderedJSON

        public init(_ key: String, _ value: OrderedJSON) {
            self.key = key
            self.value = value
        }
    }

    public subscript(key: String) -> OrderedJSON? {
        guard case .object(let members) = self else { return nil }
        return members.first { $0.key == key }?.value
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var arrayValue: [OrderedJSON]? {
        if case .array(let values) = self { return values }
        return nil
    }

    /// Replaces the member with this key in place, or appends it; `nil` removes it.
    public mutating func setMember(_ key: String, to value: OrderedJSON?) {
        guard case .object(var members) = self else { return }
        if let index = members.firstIndex(where: { $0.key == key }) {
            if let value {
                members[index].value = value
            } else {
                members.remove(at: index)
            }
        } else if let value {
            members.append(Member(key, value))
        }
        self = .object(members)
    }
}

// MARK: - Parsing

extension OrderedJSON {
    public struct ParseError: Error, Equatable, CustomStringConvertible {
        public let offset: Int
        public let reason: String

        public var description: String { "Invalid JSON at byte \(offset): \(reason)" }
    }

    public init(parsing data: Data) throws {
        var parser = Parser(bytes: Array(data))
        self = try parser.parseDocument()
    }

    private struct Parser {
        let bytes: [UInt8]
        var position = 0

        mutating func parseDocument() throws -> OrderedJSON {
            skipByteOrderMark()
            skipWhitespace()
            let value = try parseValue()
            skipWhitespace()
            guard position == bytes.count else { throw error("unexpected text after the value") }
            return value
        }

        private mutating func skipByteOrderMark() {
            if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { position = 3 }
        }

        private mutating func parseValue() throws -> OrderedJSON {
            guard let byte = peek() else { throw error("unexpected end of input") }
            switch byte {
            case UInt8(ascii: "{"): return try parseObject()
            case UInt8(ascii: "["): return try parseArray()
            case UInt8(ascii: "\""): return .string(try parseString())
            case UInt8(ascii: "t"): return try parseLiteral("true", as: .bool(true))
            case UInt8(ascii: "f"): return try parseLiteral("false", as: .bool(false))
            case UInt8(ascii: "n"): return try parseLiteral("null", as: .null)
            default: return try parseNumber()
            }
        }

        private mutating func parseObject() throws -> OrderedJSON {
            position += 1
            var members: [Member] = []
            skipWhitespace()
            if peek() == UInt8(ascii: "}") {
                position += 1
                return .object(members)
            }
            while true {
                skipWhitespace()
                guard peek() == UInt8(ascii: "\"") else { throw error("expected a key") }
                let key = try parseString()
                skipWhitespace()
                try expect(UInt8(ascii: ":"))
                skipWhitespace()
                members.append(Member(key, try parseValue()))
                skipWhitespace()
                if try endOfContainer(closing: UInt8(ascii: "}")) { return .object(members) }
            }
        }

        private mutating func parseArray() throws -> OrderedJSON {
            position += 1
            var values: [OrderedJSON] = []
            skipWhitespace()
            if peek() == UInt8(ascii: "]") {
                position += 1
                return .array(values)
            }
            while true {
                skipWhitespace()
                values.append(try parseValue())
                skipWhitespace()
                if try endOfContainer(closing: UInt8(ascii: "]")) { return .array(values) }
            }
        }

        /// Consumes a comma (more to come) or the closing bracket (done).
        private mutating func endOfContainer(closing: UInt8) throws -> Bool {
            guard let byte = peek() else { throw error("unexpected end of input") }
            position += 1
            if byte == closing { return true }
            if byte == UInt8(ascii: ",") { return false }
            throw error("expected ',' or '\(Character(Unicode.Scalar(closing)))'")
        }

        private mutating func parseString() throws -> String {
            position += 1
            var scalars = String.UnicodeScalarView()
            var pendingBytes: [UInt8] = []
            func flushBytes() throws {
                guard !pendingBytes.isEmpty else { return }
                guard let text = String(validating: pendingBytes, as: UTF8.self) else {
                    throw error("invalid UTF-8 in a string")
                }
                scalars.append(contentsOf: text.unicodeScalars)
                pendingBytes.removeAll()
            }
            while let byte = peek() {
                position += 1
                switch byte {
                case UInt8(ascii: "\""):
                    try flushBytes()
                    return String(scalars)
                case UInt8(ascii: "\\"):
                    try flushBytes()
                    scalars.append(try parseEscape())
                case 0..<0x20:
                    throw error("control character in a string")
                default:
                    pendingBytes.append(byte)
                }
            }
            throw error("unterminated string")
        }

        private mutating func parseEscape() throws -> Unicode.Scalar {
            guard let byte = peek() else { throw error("unterminated escape") }
            position += 1
            switch byte {
            case UInt8(ascii: "\""): return "\""
            case UInt8(ascii: "\\"): return "\\"
            case UInt8(ascii: "/"): return "/"
            case UInt8(ascii: "b"): return "\u{08}"
            case UInt8(ascii: "f"): return "\u{0C}"
            case UInt8(ascii: "n"): return "\n"
            case UInt8(ascii: "r"): return "\r"
            case UInt8(ascii: "t"): return "\t"
            case UInt8(ascii: "u"): return try parseUnicodeEscape()
            default: throw error("unknown escape")
            }
        }

        private mutating func parseUnicodeEscape() throws -> Unicode.Scalar {
            let first = try parseHexQuad()
            if (0xD800...0xDBFF).contains(first) {
                guard peek() == UInt8(ascii: "\\"), peek(offset: 1) == UInt8(ascii: "u") else {
                    throw error("unpaired surrogate")
                }
                position += 2
                let second = try parseHexQuad()
                guard (0xDC00...0xDFFF).contains(second) else { throw error("unpaired surrogate") }
                let combined = 0x10000 + ((first - 0xD800) << 10) + (second - 0xDC00)
                guard let scalar = Unicode.Scalar(combined) else { throw error("invalid code point") }
                return scalar
            }
            guard let scalar = Unicode.Scalar(first) else { throw error("invalid code point") }
            return scalar
        }

        private mutating func parseHexQuad() throws -> UInt32 {
            guard position + 4 <= bytes.count,
                let text = String(validating: bytes[position..<position + 4], as: UTF8.self),
                let value = UInt32(text, radix: 16)
            else { throw error("invalid \\u escape") }
            position += 4
            return value
        }

        private mutating func parseNumber() throws -> OrderedJSON {
            let start = position
            let numberBytes = Set("+-0123456789.eE".utf8)
            while let byte = peek(), numberBytes.contains(byte) {
                position += 1
            }
            guard position > start, let text = String(validating: bytes[start..<position], as: UTF8.self),
                Double(text) != nil, text.first != "+"
            else { throw error("invalid value") }
            return .number(text)
        }

        private mutating func parseLiteral(_ literal: String, as value: OrderedJSON) throws -> OrderedJSON {
            let literalBytes = Array(literal.utf8)
            guard bytes[position...].starts(with: literalBytes) else { throw error("invalid value") }
            position += literalBytes.count
            return value
        }

        private mutating func expect(_ byte: UInt8) throws {
            guard peek() == byte else { throw error("expected '\(Character(Unicode.Scalar(byte)))'") }
            position += 1
        }

        private mutating func skipWhitespace() {
            while let byte = peek(), [0x20, 0x0A, 0x0D, 0x09].contains(byte) {
                position += 1
            }
        }

        private func peek(offset: Int = 0) -> UInt8? {
            position + offset < bytes.count ? bytes[position + offset] : nil
        }

        private func error(_ reason: String) -> ParseError {
            ParseError(offset: position, reason: reason)
        }
    }
}

// MARK: - Writing

extension OrderedJSON {
    /// Pretty-printed with two-space indentation, as Claude Code writes its own settings.
    public func serialized() -> Data {
        var text = ""
        write(into: &text, indentLevel: 0)
        text.append("\n")
        return Data(text.utf8)
    }

    private func write(into text: inout String, indentLevel: Int) {
        let indent = String(repeating: "  ", count: indentLevel)
        let innerIndent = String(repeating: "  ", count: indentLevel + 1)
        switch self {
        case .object(let members):
            guard !members.isEmpty else {
                text.append("{}")
                return
            }
            text.append("{\n")
            for (index, member) in members.enumerated() {
                text.append(innerIndent)
                text.append(Self.quoted(member.key))
                text.append(": ")
                member.value.write(into: &text, indentLevel: indentLevel + 1)
                text.append(index < members.count - 1 ? ",\n" : "\n")
            }
            text.append(indent + "}")
        case .array(let values):
            guard !values.isEmpty else {
                text.append("[]")
                return
            }
            text.append("[\n")
            for (index, value) in values.enumerated() {
                text.append(innerIndent)
                value.write(into: &text, indentLevel: indentLevel + 1)
                text.append(index < values.count - 1 ? ",\n" : "\n")
            }
            text.append(indent + "]")
        case .string(let value):
            text.append(Self.quoted(value))
        case .number(let value):
            text.append(value)
        case .bool(let value):
            text.append(value ? "true" : "false")
        case .null:
            text.append("null")
        }
    }

    private static func quoted(_ value: String) -> String {
        var result = "\""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"": result.append("\\\"")
            case "\\": result.append("\\\\")
            case "\n": result.append("\\n")
            case "\r": result.append("\\r")
            case "\t": result.append("\\t")
            case "\u{08}": result.append("\\b")
            case "\u{0C}": result.append("\\f")
            case _ where scalar.value < 0x20:
                let hex = String(scalar.value, radix: 16)
                result.append("\\u" + String(repeating: "0", count: 4 - hex.count) + hex)
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        result.append("\"")
        return result
    }
}
