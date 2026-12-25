#if Client && Server && !os(Windows)
    import IETF_RFC_3986
    import IETF_RFC_6455
    import TLS
    import WebSocket
    import WebSocket_Client

    extension Autobahn {
        struct Unanswered: Swift.Error {}

        static func call(_ base: Swift.String) async throws {
            let client = WebSocket.Client(tls: TLS.Client(verification: .trusted(TLS.Trust(anchors: []))), settings: settings)
            let count = try await client.open(.init("\(base)/getCaseCount")) { connection throws(WebSocket.Failure) in
                for try await message in connection.messages {
                    if case .text(let text) = message { return Swift.Int(text) }
                }
                return nil
            }
            guard let count else { throw Unanswered() }
            for number in 1...count {
                do {
                    try await client.open(.init("\(base)/runCase?case=\(number)&agent=\(agent)"), echo)
                } catch {}
            }
            try await client.open(.init("\(base)/updateReports?agent=\(agent)")) { connection throws(WebSocket.Failure) in
                for try await _ in connection.messages {}
            }
        }
    }
#endif
