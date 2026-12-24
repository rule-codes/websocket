#if Client && !os(Windows)
    import Byte
    import Clock_Concurrency
    import Either
    import IETF_RFC_3986
    import IETF_RFC_6455
    import IETF_RFC_9110
    import IO
    import Kernel
    import Socket
    import Socket_Event
    import Stream
    import Stream_Test_Support
    import TLS
    import Testing
    import WebSocket
    import WebSocket_Client

    @Suite struct `WebSocket.Client Tests` {
        typealias Message = IETF.RFC.`6455`.Message

        static let client = WebSocket.Client(tls: TLS.Client(verification: .trusted(TLS.Trust(anchors: []))), settings: .init(heartbeat: nil))

        static func echo(_ end: inout Stream.Memory.Duplex?, adding: String = "") async throws -> String {
            var server = Answering(end.take()!)
            let head = try await server.accept(adding: adding)
            try await server.echo()
            return head
        }

        static func greet(_ end: inout Stream.Memory.Duplex?) async throws {
            var server = Answering(end.take()!)
            _ = try await server.accept(then: [0x81, 0x01, 0x61, 0x88, 0x00])
            try await server.writer.finish()
        }

        static func answer(_ end: inout Stream.Memory.Duplex?, _ text: String) async throws {
            var server = Answering(end.take()!)
            _ = try await server.messages.next()
            try await server.write(text)
            try await server.writer.finish()
        }

        static func exchange(_ connection: WebSocket.Connection) async throws -> Message? {
            try await connection.send(.text("hello"))
            for try await message in connection.messages { return message }
            return nil
        }

        @Test
        func `the request carries the address, the caller's fields and the subprotocols, and the answer's choice comes back`() async throws {
            let ends = Stream.Memory.pair()
            var end: Stream.Memory.Duplex? = ends.second
            async let head = Self.echo(&end, adding: "Sec-WebSocket-Protocol: b\r\n")
            let token = IETF.RFC.`9110`.Field(name: .authorization, value: .init(unchecked: "Bearer x"))
            let protocols = [try IETF.RFC.`9110`.Token("a"), try IETF.RFC.`9110`.Token("b")]
            let (message, chosen) = try await Self.client.open(
                .init("ws://example.com:8080/live?room=1"),
                over: ends.first,
                headers: [token],
                subprotocols: protocols
            ) { connection in (try await Self.exchange(connection), connection.subprotocol) }
            #expect(message == .text("hello"))
            #expect(chosen == protocols[1])
            let lines = try await head.split(separator: "\r\n")
            #expect(lines.first == "GET /live?room=1 HTTP/1.1")
            #expect(lines.contains("Host: example.com:8080"))
            #expect(lines.contains("Authorization: Bearer x"))
            #expect(lines.contains("Sec-WebSocket-Protocol: a, b"))
        }

        @Test
        func `frames that come with the answer are the first the client reads`() async throws {
            let ends = Stream.Memory.pair()
            var end: Stream.Memory.Duplex? = ends.second
            async let served: Void = Self.greet(&end)
            let received = try await Self.client.open(.init("ws://example.com"), over: ends.first) { connection in
                var received: [Message] = []
                for try await message in connection.messages { received.append(message) }
                return received
            }
            #expect(received == [.text("a")])
            try await served
        }

        @Test
        func `an answer that refuses comes out with its status and fields`() async throws {
            let ends = Stream.Memory.pair()
            var end: Stream.Memory.Duplex? = ends.second
            async let answered: Void = Self.answer(&end, "HTTP/1.1 401 Unauthorized\r\nWWW-Authenticate: Basic\r\nContent-Length: 0\r\n\r\n")
            let failure = await Self.failure(over: ends.first)
            guard case .refused(let status, let headers) = failure else {
                Issue.record("\(String(describing: failure))")
                return
            }
            #expect(status == .unauthorized && headers[.wwwAuthenticate].first?.text == "Basic")
            try await answered
        }

        @Test
        func `an answer with another key's accept is no handshake`() async throws {
            let ends = Stream.Memory.pair()
            var end: Stream.Memory.Duplex? = ends.second
            let head = "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=\r\n\r\n"
            async let answered: Void = Self.answer(&end, head)
            guard case .handshake(.accept) = await Self.failure(over: ends.first) else {
                Issue.record("accepted")
                return
            }
            try await answered
        }

        @Test
        func `a server that hangs up before it answers is a loss`() async throws {
            let ends = Stream.Memory.pair()
            var end: Stream.Memory.Duplex? = ends.second
            async let answered: Void = Self.answer(&end, "")
            guard case .lost = await Self.failure(over: ends.first) else {
                Issue.record("not lost")
                return
            }
            try await answered
        }

        @Test
        func `an opening that takes too long expires`() async throws {
            let ends = Stream.Memory.pair()
            var client = WebSocket.Client(tls: Self.client.tls, settings: Self.client.settings, clock: Clock.Immediate())
            client.opening = .seconds(1)
            guard case .expired = await Self.failure(over: ends.first, by: client) else {
                Issue.record("not expired")
                return
            }
        }

        @Test(arguments: ["http://example.com/", "ws:///path", "ws://example.com:65536/", "ws://example.com/#part", "/path"])
        func `an address that is not one of WebSocket is refused`(address: String) async throws {
            await #expect {
                try await Self.client.open(.init(address)) { _ in }
            } throws: { error in
                if case .left(.address) = error as? Either<WebSocket.Client.Error, Never> { true } else { false }
            }
        }

        @Test
        func `an address of an unknown version is an unsupported mechanism`() async throws {
            await #expect {
                try await Self.client.open(.init("ws://[v1.fe80::a+en1]/")) { _ in }
            } throws: { error in
                "\(error)".contains("unsupportedAddressMechanism(versionFlag: \"1\")")
            }
        }

        @Test
        func `a field that belongs to the handshake is refused`() async throws {
            let ends = Stream.Memory.pair()
            let headers: IETF.RFC.`9110`.Message.Headers = [.init(name: .webSocketKey, value: .init(unchecked: "x"))]
            guard case .field(.webSocketKey) = await Self.failure(over: ends.first, headers: headers) else {
                Issue.record("not refused")
                return
            }
        }

        static func failure(
            over stream: consuming Stream.Memory.Duplex,
            by client: WebSocket.Client = client,
            headers: IETF.RFC.`9110`.Message.Headers = []
        ) async -> WebSocket.Client.Error? {
            do throws(Either<WebSocket.Client.Error, Never>) {
                try await client.open(IETF.RFC.`3986`.URI(unchecked: "ws://example.com/"), over: stream, headers: headers) { _ in }
                return nil
            } catch {
                if case .left(let failure) = error { return failure }
                return nil
            }
        }

        @Test
        func `an address of ws opens over a socket`() async throws {
            let io = try IO<Socket.Capabilities>.platform()
            let listener = try await Socket.Listener(on: .ipv4(.loopback(port: 0)), io: io)
            guard case .ipv4(let address)? = try listener.address else { return }
            async let served: Void = Self.accept(listener)
            let message = try await Self.client.open(.init("ws://127.0.0.1:\(address.port)/"), Self.exchange)
            #expect(message == .text("hello"))
            try await served
        }

        static func accept(_ listener: borrowing Socket.Listener) async throws {
            let accepted = try await listener.accept()
            var server = Answering(accepted.connection)
            _ = try await server.accept()
            try await server.echo()
        }

        #if os(Linux)
            @Test
            func `an address of wss opens over TLS, and only for a trusted certificate`() async throws {
                let io = try IO<Socket.Capabilities>.platform()
                var terminator = try await Terminator(io: io)
                let address = try IETF.RFC.`3986`.URI("wss://localhost:\(terminator.port)/")
                var end = terminator.end.take()
                async let served: Void = Self.serve(&end)
                let tls = TLS.Client(verification: .trusted(terminator.trust))
                let client = WebSocket.Client(tls: tls, settings: .init(heartbeat: nil))
                #expect(try await client.open(address, Self.exchange) == .text("hello"))
                try await served
            }

            @Test
            func `a certificate that is not trusted ends the opening`() async throws {
                var terminator = try await Terminator(io: .platform())
                let address = try IETF.RFC.`3986`.URI("wss://localhost:\(terminator.port)/")
                let end = terminator.end.take()
                await #expect {
                    try await Self.client.open(address) { _ in }
                } throws: { error in
                    if case .left(.secure(.certificate)) = error as? Either<WebSocket.Client.Error, Never> { true } else { false }
                }
                _ = consume end
            }

            static func serve(_ end: inout Socket.Connection?) async throws {
                var server = Answering(end.take()!)
                _ = try await server.accept()
                try await server.echo()
            }
        #endif
    }
#endif
