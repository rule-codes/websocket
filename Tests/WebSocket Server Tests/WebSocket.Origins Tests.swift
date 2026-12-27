#if Server && !os(Windows)
    import Byte
    import IETF_RFC_6455
    import IETF_RFC_9110
    import Testing
    import WebSocket
    import WebSocket_Server

    @Suite struct `WebSocket.Origins Tests` {
        static func handshake(_ origin: String?) throws -> IETF.RFC.`6455`.Handshake {
            try IETF.RFC.`6455`.Handshake(
                target: .asterisk,
                host: .init("a.example:8080"),
                key: #require(.init("dGhlIHNhbXBsZSBub25jZQ==")),
                origin: origin.map { IETF.RFC.`9110`.Field.Value(unchecked: $0) }
            )
        }

        @Test(
            arguments: [
                (nil, true), ("http://a.example:8080", true), ("http://a.example", false), ("http://b.example:8080", false), ("null", false), ("http://[", false),
            ] as [(String?, Bool)]
        )
        func `the same origin is one with the host and port asked for`(origin: String?, accepted: Bool) throws {
            #expect(try WebSocket.Origins.same.accept(Self.handshake(origin)) == accepted)
        }

        @Test
        func `listed origins are accepted and others are not`() throws {
            let origins = WebSocket.Origins.listed([.init(unchecked: "https://b.example")])
            #expect(try origins.accept(Self.handshake("https://b.example")))
            #expect(try !origins.accept(Self.handshake("http://a.example:8080")))
            #expect(try WebSocket.Origins.all.accept(Self.handshake("null")))
        }
    }
#endif
