import Foundation
import Network
import os

/// A tiny HTTP server on 127.0.0.1 that receives Claude Code hooks.
///
/// It accepts only `POST` to the hook path with the right bearer token, and hands each request's body and
/// headers to `handler`. The handler may take its time (a held permission), so every connection is served on
/// its own; the server answers and closes it when the handler returns.
public final class LocalHookServer: @unchecked Sendable {
    /// What the handler answers: the response body, or `nil` for an empty one.
    public typealias Handler = @Sendable (HTTPRequest) async -> Data?

    private static let logger = Logger(subsystem: "com.ismailelbadawy.dynamic", category: "hooks")

    private let requestedPort: UInt16
    private let token: String
    private let handler: Handler
    private let queue = DispatchQueue(label: "com.ismailelbadawy.dynamic.hook-server")
    private var listener: NWListener?

    /// `port` 0 lets the system pick a free port; `start()` returns the port in use.
    public init(port: UInt16, token: String, handler: @escaping Handler) {
        self.requestedPort = port
        self.token = token
        self.handler = handler
    }

    /// Starts listening and returns the port once the server is ready.
    @discardableResult
    public func start() async throws -> UInt16 {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = .hostPort(
            host: NWEndpoint.Host(HookEndpoint.host),
            port: NWEndpoint.Port(rawValue: requestedPort) ?? .any
        )
        let listener = try NWListener(using: parameters)
        self.listener = listener
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        return try await withCheckedThrowingContinuation { continuation in
            let resumer = OnceResumer(continuation)
            listener.stateUpdateHandler = { [weak listener] state in
                switch state {
                case .ready:
                    resumer.resume(returning: listener?.port?.rawValue ?? 0)
                case .failed(let error):
                    Self.logger.error("Hook server failed: \(error.localizedDescription, privacy: .public)")
                    resumer.resume(throwing: error)
                    listener?.cancel()
                case .cancelled:
                    resumer.resume(throwing: CancellationError())
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }
    }

    public func stop() {
        listener?.cancel()
        listener = nil
    }

    private func accept(_ connection: NWConnection) {
        guard Self.isLoopback(connection.endpoint) else {
            connection.cancel()
            return
        }
        connection.start(queue: queue)
        receive(on: connection, parser: HTTPRequestParser())
    }

    private func receive(on connection: NWConnection, parser: HTTPRequestParser) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) {
            [weak self] data, _, isComplete, error in
            guard let self else { return }
            var parser = parser
            let result = data.map { parser.append($0) } ?? .needMoreData
            switch result {
            case .complete(let request):
                self.respond(to: request, on: connection)
            case .invalid(let status):
                Self.send(status: status, body: nil, on: connection)
            case .needMoreData:
                if isComplete || error != nil {
                    connection.cancel()
                } else {
                    self.receive(on: connection, parser: parser)
                }
            }
        }
    }

    private func respond(to request: HTTPRequest, on connection: NWConnection) {
        guard request.path == HookEndpoint.path else {
            Self.send(status: 404, body: nil, on: connection)
            return
        }
        guard request.method == "POST" else {
            Self.send(status: 405, body: nil, on: connection)
            return
        }
        guard Self.constantTimeEquals(request.headers["authorization"] ?? "", "Bearer \(token)") else {
            Self.send(status: 401, body: nil, on: connection)
            return
        }
        let handler = handler
        Task {
            let body = await handler(request)
            Self.send(status: 200, body: body, on: connection)
        }
    }

    private static func send(status: Int, body: Data?, on connection: NWConnection) {
        let reason = [
            200: "OK", 400: "Bad Request", 401: "Unauthorized", 404: "Not Found", 405: "Method Not Allowed",
            413: "Payload Too Large", 431: "Request Header Fields Too Large",
        ]
        var head = "HTTP/1.1 \(status) \(reason[status] ?? "Error")\r\n"
        head += "Content-Length: \(body?.count ?? 0)\r\n"
        if body != nil {
            head += "Content-Type: application/json\r\n"
        }
        head += "Connection: close\r\n\r\n"
        var response = Data(head.utf8)
        if let body {
            response.append(body)
        }
        connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
    }

    private static func isLoopback(_ endpoint: NWEndpoint) -> Bool {
        guard case .hostPort(let host, _) = endpoint else { return false }
        switch host {
        case .ipv4(let address): return address.isLoopback
        case .ipv6(let address): return address.isLoopback
        case .name(let name, _): return name == "localhost"
        @unknown default: return false
        }
    }

    private static func constantTimeEquals(_ left: String, _ right: String) -> Bool {
        let leftBytes = Array(left.utf8)
        let rightBytes = Array(right.utf8)
        var difference = UInt8(truncatingIfNeeded: leftBytes.count ^ rightBytes.count)
        for index in 0..<max(leftBytes.count, rightBytes.count) {
            let leftByte = index < leftBytes.count ? leftBytes[index] : 0
            let rightByte = index < rightBytes.count ? rightBytes[index] : 0
            difference |= leftByte ^ rightByte
        }
        return difference == 0
    }
}

/// Resumes a continuation once; later state changes are ignored.
private final class OnceResumer<Value: Sendable>: @unchecked Sendable {
    private var continuation: CheckedContinuation<Value, any Error>?
    private let lock = NSLock()

    init(_ continuation: CheckedContinuation<Value, any Error>) {
        self.continuation = continuation
    }

    func resume(returning value: Value) {
        take()?.resume(returning: value)
    }

    func resume(throwing error: any Error) {
        take()?.resume(throwing: error)
    }

    private func take() -> CheckedContinuation<Value, any Error>? {
        lock.withLock {
            defer { continuation = nil }
            return continuation
        }
    }
}
