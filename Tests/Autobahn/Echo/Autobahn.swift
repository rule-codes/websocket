#if Client && Server && !os(Windows)
    import IETF_RFC_6455
    import WebSocket

    @main enum Autobahn {
        struct Usage: Swift.Error {}

        static let agent = "rule.codes"

        static let settings = WebSocket.Settings(frame: 33_554_432, message: 33_554_432, heartbeat: nil)

        static func main() async throws {
            switch Swift.Array(Swift.CommandLine.arguments.dropFirst()) {
            case let arguments where arguments.count == 2 && arguments[0] == "server":
                guard let port = Swift.UInt16(arguments[1]) else { throw Usage() }
                try await serve(port: port)

            case let arguments where arguments.count == 2 && arguments[0] == "client":
                try await call(arguments[1])

            case ["judge"]:
                try judge()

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
