import Foundation

/// One HTTP/1.1 request, as far as the hook server needs it.
public struct HTTPRequest: Equatable, Sendable {
    public let method: String
    public let path: String
    /// Header names lower-cased.
    public let headers: [String: String]
    public let body: Data
}

/// Collects bytes from a connection until a whole HTTP request has arrived.
struct HTTPRequestParser {
    enum Result: Equatable {
        case needMoreData
        case complete(HTTPRequest)
        case invalid(status: Int)
    }

    static let maximumHeaderBytes = 64 * 1024
    static let maximumBodyBytes = 4 * 1024 * 1024
    private static let headerEnd = Data("\r\n\r\n".utf8)

    private var buffer = Data()

    mutating func append(_ data: Data) -> Result {
        buffer.append(data)
        return parse()
    }

    private func parse() -> Result {
        guard let headerRange = buffer.range(of: Self.headerEnd) else {
            return buffer.count > Self.maximumHeaderBytes ? .invalid(status: 431) : .needMoreData
        }
        guard let headerText = String(data: buffer[buffer.startIndex..<headerRange.lowerBound], encoding: .utf8)
        else { return .invalid(status: 400) }
        var lines = headerText.components(separatedBy: "\r\n")
        let requestLine = lines.removeFirst().split(separator: " ")
        guard requestLine.count == 3 else { return .invalid(status: 400) }
        let headers = Self.parseHeaders(lines)
        let bodyBytes = buffer[headerRange.upperBound...]
        let body: Data
        if headers["transfer-encoding"]?.lowercased().contains("chunked") == true {
            switch Self.dechunk(Data(bodyBytes)) {
            case .none: return .needMoreData
            case .some(.none): return .invalid(status: 400)
            case .some(.some(let decoded)): body = decoded
            }
        } else {
            let length = Int(headers["content-length"] ?? "0") ?? -1
            guard length >= 0 else { return .invalid(status: 400) }
            guard length <= Self.maximumBodyBytes else { return .invalid(status: 413) }
            guard bodyBytes.count >= length else { return .needMoreData }
            body = Data(bodyBytes.prefix(length))
        }
        return .complete(
            HTTPRequest(method: String(requestLine[0]), path: String(requestLine[1]), headers: headers, body: body)
        )
    }

    private static func parseHeaders(_ lines: [String]) -> [String: String] {
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }
        return headers
    }

    /// `nil` while incomplete, `.some(nil)` when malformed.
    private static func dechunk(_ data: Data) -> Data?? {
        var decoded = Data()
        var index = data.startIndex
        let lineEnd = Data("\r\n".utf8)
        while true {
            guard let sizeEnd = data.range(of: lineEnd, in: index..<data.endIndex) else { return nil }
            let sizeText =
                String(data: data[index..<sizeEnd.lowerBound], encoding: .utf8)?
                .split(separator: ";").first.map(String.init) ?? ""
            guard let size = Int(sizeText.trimmingCharacters(in: .whitespaces), radix: 16), size >= 0 else {
                return .some(nil)
            }
            let chunkStart = sizeEnd.upperBound
            if size == 0 { return .some(decoded) }
            guard data.distance(from: chunkStart, to: data.endIndex) >= size + 2 else { return nil }
            let chunkEnd = data.index(chunkStart, offsetBy: size)
            decoded.append(data[chunkStart..<chunkEnd])
            guard decoded.count <= maximumBodyBytes else { return .some(nil) }
            index = data.index(chunkEnd, offsetBy: 2)
        }
    }
}
