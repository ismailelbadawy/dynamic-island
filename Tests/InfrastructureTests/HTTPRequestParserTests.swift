import Foundation
import Infrastructure
import Testing

private let tokenForParser = String(repeating: "11", count: 32)

/// Sends raw bytes, so the tests control exactly how the request is framed.
private func sendRaw(_ request: String, to port: UInt16) throws -> String {
    try RawSocketClient(port: port).exchange(Data(request.utf8))
}

/// A blocking BSD-socket client, good enough for a loopback test.
private struct RawSocketClient {
    let port: UInt16

    func exchange(_ data: Data) throws -> String {
        let socketDescriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard socketDescriptor >= 0 else { throw POSIXError(.EIO) }
        defer { close(socketDescriptor) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let connected = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(socketDescriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard connected == 0 else { throw POSIXError(.ECONNREFUSED) }
        _ = data.withUnsafeBytes { send(socketDescriptor, $0.baseAddress, data.count, 0) }
        var response = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = recv(socketDescriptor, &buffer, buffer.count, 0)
            guard count > 0 else { break }
            response.append(contentsOf: buffer[0..<count])
        }
        return String(decoding: response, as: UTF8.self)
    }
}

@Test func chunkedBodyIsReassembled() async throws {
    let server = LocalHookServer(port: 0, token: tokenForParser) { request in request.body }
    let port = try await server.start()
    defer { server.stop() }

    let response = try sendRaw(
        "POST /dynamic-island/hook HTTP/1.1\r\nHost: 127.0.0.1\r\nAuthorization: Bearer \(tokenForParser)\r\n"
            + "Transfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n6\r\n world\r\n0\r\n\r\n",
        to: port
    )

    #expect(response.hasPrefix("HTTP/1.1 200 OK"))
    #expect(response.hasSuffix("hello world"))
}

@Test func getIsNotAllowed() async throws {
    let server = LocalHookServer(port: 0, token: tokenForParser) { _ in nil }
    let port = try await server.start()
    defer { server.stop() }

    let response = try sendRaw(
        "GET /dynamic-island/hook HTTP/1.1\r\nAuthorization: Bearer \(tokenForParser)\r\n\r\n",
        to: port
    )

    #expect(response.hasPrefix("HTTP/1.1 405"))
}

@Test func oversizedBodyIsRefusedBeforeItArrives() async throws {
    let server = LocalHookServer(port: 0, token: tokenForParser) { _ in nil }
    let port = try await server.start()
    defer { server.stop() }

    let response = try sendRaw(
        "POST /dynamic-island/hook HTTP/1.1\r\nContent-Length: 999999999\r\n\r\n",
        to: port
    )

    #expect(response.hasPrefix("HTTP/1.1 413"))
}
