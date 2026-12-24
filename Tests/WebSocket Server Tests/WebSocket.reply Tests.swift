#if Server && !os(Windows)
    import Byte
    import HTTP
    import HTTP_Server
    import HTTP_Server_Socket
    import IETF_RFC_3986
    import IETF_RFC_6455
    import IETF_RFC_9110
    import Testing
    import WebSocket
    import WebSocket_Server
    #if Client
        import TLS
        import WebSocket_Client
    #endif

    @Suite struct `WebSocket.reply Tests` {
        typealias Message = IETF.RFC.`6455`.Message

        @Test
        func `a request to switch gets 101 and a connection that carries large messages both ways`() async throws {
            let serving = try await Serving { request in
                WebSocket.reply(to: request, subprotocols: [IETF.RFC.`9110`.Token(unchecked: "chat")], settings: quiet, echo)
            }
            defer { serving.task.cancel() }
            let (head, stream) = try await serving.connect("Sec-WebSocket-Protocol: other, chat\r\n")
            #expect(head.hasPrefix("HTTP/1.1 101"))
            #expect(head.contains("s3pPLMBiTxaQ9kYGzzhZRbK+xOo="))
            #expect(head.lowercased().contains("sec-websocket-protocol: chat\r\n"))
            #expect(head.lowercased().split(separator: "\r\n").count { $0.hasPrefix("upgrade:") } == 1)
            let sent = (0..<4).map { Message.binary([Byte](repeating: Byte(bitPattern: $0), count: 300_000)) }
            let received = try await stream.run { connection in
                async let sending: Void = { for message in sent { try await connection.send(message) } }()
                var received: [Message] = []
                for try await message in connection.messages {
                    received.append(message)
                    if received.count == sent.count { break }
                }
                try await sending
                return received
            }
            #expect(received == sent)
        }

        @Test
        func `a server that stops says it is going away`() async throws {
            let serving = try await Serving { request in WebSocket.reply(to: request, settings: quiet, echo) }
            let (_, stream) = try await serving.connect()
            let closing = try await stream.run { connection in
                try await connection.send(.text("on"))
                for try await _ in connection.messages { serving.task.cancel() }
                return await connection.closing
            }
            #expect(closing.received?.code == .goingAway)
            try await serving.task.value
        }

        @Test
        func `a page of another origin is refused with 403, one of its own is not`() async throws {
            let serving = try await Serving { request in WebSocket.reply(to: request, settings: quiet, echo) }
            defer { serving.task.cancel() }
            #expect(try await serving.connect("Origin: https://evil.example\r\n").head.hasPrefix("HTTP/1.1 403"))
            #expect(try await serving.connect("Origin: http://localhost\r\n").head.hasPrefix("HTTP/1.1 101"))
        }

        @Test
        func `a request that is no handshake gets the answer of its fault`() throws {
            var request = IETF.RFC.`9110`.Message.Request<[Byte]>(method: .get, target: .asterisk, headers: [])
            #expect(Self.status(WebSocket.reply(to: request, echo)) == .badRequest)
            for (name, value) in [("Host", "a"), ("Upgrade", "websocket"), ("Connection", "Upgrade"), ("Sec-WebSocket-Version", "8")] {
                request.headers.append(.init(name: .init(unchecked: name), value: .init(unchecked: value)))
            }
            #expect(Self.status(WebSocket.reply(to: request, echo)) == .upgradeRequired)
        }

        static func status(_ reply: HTTP.Server.Responder.Reply) -> IETF.RFC.`9110`.Status? {
            if case .answer(.whole(let response)) = reply { response.status } else { nil }
        }

        #if Client
            @Test
            func `the client of this package opens the server of this package`() async throws {
                let chat = IETF.RFC.`9110`.Token(unchecked: "chat")
                let serving = try await Serving { request in WebSocket.reply(to: request, subprotocols: [chat], settings: quiet, echo) }
                defer { serving.task.cancel() }
                let client = WebSocket.Client(tls: TLS.Client(verification: .trusted(TLS.Trust(anchors: []))), settings: quiet)
                let (message, chosen) = try await client.open(.init("ws://localhost:\(serving.port)/live"), subprotocols: [chat]) { connection in
                    try await connection.send(.text("hello"))
                    for try await message in connection.messages { return (message as Message?, connection.subprotocol) }
                    return (nil, nil)
                }
                #expect(message == .text("hello"))
                #expect(chosen == chat)
            }
        #endif
    }
#endif
