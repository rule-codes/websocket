#if Client && Server && !os(Windows)
    import HTTP
    import HTTP_Server
    import HTTP_Server_Socket
    import IETF_RFC_3986
    import WebSocket
    import WebSocket_Server

    extension Autobahn {
        static func serve(port: Swift.UInt16) async throws {
            let responder = HTTP.Server.Responder(
                limit: { _ in 64 },
                log: { _ in },
                switching: { request in
                    WebSocket.reply(to: request, from: .all, settings: settings, echo)
                }
            )
            try await responder.serve(host: try IETF.RFC.`3986`.URI.Host("127.0.0.1"), port: .init(port))
        }
    }
#endif
