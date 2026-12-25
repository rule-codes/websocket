#if Client && Server && !os(Windows)
    import IETF_RFC_6455
    import WebSocket

    @main enum Autobahn {
        struct Usage: Swift.Error {}

        static let agent = "rule.codes"

        static let settings = WebSocket.Settings(frame: 33_554_432, message: 33_554_432, heartbeat: nil)

        static func main() async throws {
            let arguments = Swift.Array(Swift.CommandLine.arguments.dropFirst())
            guard arguments.count == 2 else { throw Usage() }
            switch (arguments[0], arguments[1]) {
            case ("server", let port):
                guard let port = Swift.UInt16(port) else { throw Usage() }
                try await serve(port: port)

            case ("client", let address):
                try await call(address)

            case ("judge", "server"):
                try judge(as: .server)

            case ("judge", "client"):
                try judge(as: .client)

            default:
                throw Usage()
            }
        }

        @Sendable static func echo(_ connection: WebSocket.Connection) async throws(WebSocket.Failure) {
            for try await message in connection.messages { try await connection.send(message) }
        }
    }
#else
    @main enum Autobahn {
        struct Unavailable: Swift.Error {}

        static func main() throws {
            throw Unavailable()
        }
    }
#endif
