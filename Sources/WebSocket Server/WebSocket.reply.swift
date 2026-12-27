#if Server && !os(Windows)
    public import Clock_Concurrency
    public import HTTP
    public import HTTP_Server
    public import HTTP_Server_Socket
    import IETF_RFC_6455
    public import IETF_RFC_9110
    public import WebSocket

    extension WebSocket {
        public static func reply<Content, Fault: Swift.Error>(
            to request: IETF.RFC.`9110`.Message.Request<Content>,
            from origins: Origins = .same,
            subprotocols: [IETF.RFC.`9110`.Token] = [],
            settings: Settings = Settings(),
            clock: some Clock.`Protocol`<Duration> & Sendable = ContinuousClock(),
            _ body: @escaping @Sendable (Connection) async throws(Fault) -> Void
        ) -> HTTP.Server.Responder.Reply {
            do {
                let handshake = try IETF.RFC.`6455`.Handshake(request, version: IETF.RFC.`9110`.Version(major: 1, minor: 1))
                guard origins.accept(handshake) else { return .answer(.whole(IETF.RFC.`9110`.Message.Response(status: .forbidden))) }
                let subprotocol = subprotocols.first { handshake.subprotocols.contains($0) }
                let response = try handshake.response(subprotocol: subprotocol)
                let headers = response.headers.filter { $0.name != .upgrade && $0.name != .connection }
                return .switching(
                    try HTTP.Server.Responder.Switch(
                        upgrading: request,
                        to: "websocket",
                        headers: IETF.RFC.`9110`.Message.Headers(headers)
                    ) { (stream: consuming HTTP.Server.Responder.Switch.Connection, stop: HTTP.Server.Responder.Switch.Stop) async throws(Fault) in
                        try await run(over: stream, as: .server, subprotocol: subprotocol, settings: settings, clock: clock) {
                            (connection: Connection) async throws(Fault) in
                            async let _: Void = leave(connection, after: stop)
                            try await body(connection)
                        }
                    }
                )
            } catch let error as IETF.RFC.`6455`.Handshake.Error {
                return .answer(.whole(error.response()))
            } catch {
                return .answer(.whole(IETF.RFC.`9110`.Message.Response(status: .badRequest)))
            }
        }

        private static func leave(_ connection: Connection, after stop: HTTP.Server.Responder.Switch.Stop) async {
            var stops = stop.makeAsyncIterator()
            _ = await stops.next()
            guard !Task.isCancelled else { return }
            await connection.close(.away)
        }
    }
#endif
