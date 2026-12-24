#if Server && !os(Windows)
    import Byte
    import HTTP
    import HTTP_Server
    import HTTP_Server_Socket
    import IETF_RFC_3986
    import IETF_RFC_6455
    import IETF_RFC_9110
    import IO
    import Kernel
    import Socket
    import Socket_Event
    import Stream
    import WebSocket
    import WebSocket_Server

    let quiet = WebSocket.Settings(frame: 4_194_304, message: 4_194_304, heartbeat: nil)

    @Sendable func echo(_ connection: WebSocket.Connection) async throws {
        for try await message in connection.messages { try await connection.send(message) }
    }

    struct Serving {
        let task: Task<Void, any Swift.Error>

        let port: Int

        init(_ answer: @escaping @Sendable (IETF.RFC.`9110`.Message.Request<[Byte]>) async -> HTTP.Server.Responder.Reply) async throws {
            let (ports, port) = AsyncStream<Int>.makeStream()
            let responder = HTTP.Server.Responder(
                limit: { _ in 64 },
                log: { event in if case .started(_, let bound) = event { port.yield(bound) } },
                switching: answer
            )
            self.task = Task { try await responder.serve(host: try IETF.RFC.`3986`.URI.Host("127.0.0.1"), port: .init(0)) }
            var started = ports.makeAsyncIterator()
            self.port = await started.next() ?? 0
        }

        func connect(_ fields: String = "") async throws -> (head: String, stream: Held) {
            let port = try IETF.RFC.`768`.Port(IETF.RFC.`3986`.URI.Port(ascii: [Byte](utf8: "\(port)")).value)
            var stream = try await Socket.connect(to: .ipv4(.loopback(port: port)), io: .platform())
            let request =
                "GET /live HTTP/1.1\r\nHost: localhost\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\(fields)\r\n"
            try await stream.writer.write([Byte](utf8: request).span)
            var head: [UInt8] = []
            while !head.suffix(4).elementsEqual("\r\n\r\n".utf8) {
                var byte = Byte(0)
                let end: Void? = try await withUnsafeTemporary(&byte, &stream.reader)
                if end != nil { break }
                head.append(byte.bitPattern)
            }
            return (String(decoding: head, as: UTF8.self), Held(stream))
        }
    }

    func withUnsafeTemporary(_ byte: inout Byte, _ reader: inout Socket.Reader) async throws -> Void? {
        let scratch = UnsafeMutableBufferPointer<Byte>.allocate(capacity: 1)
        defer { unsafe scratch.deallocate() }
        var output = unsafe OutputSpan(buffer: scratch, initializedCount: 0)
        let end: Void? = try await reader.read(into: &output)
        if unsafe output.finalize(for: scratch) == 1 { byte = unsafe scratch[0] }
        return end
    }

    actor Held {
        struct Taken: Swift.Error {}

        var stream: Socket.Connection?

        init(_ stream: consuming Socket.Connection) { self.stream = consume stream }

        func run<Value: Sendable>(_ body: @Sendable (WebSocket.Connection) async throws -> Value) async throws -> Value {
            guard let stream = stream.take() else { throw Taken() }
            return try await WebSocket.run(over: stream, as: .client(masking: Random.System()), settings: quiet, body)
        }
    }
#endif
