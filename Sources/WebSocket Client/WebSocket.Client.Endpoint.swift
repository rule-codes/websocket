#if Client && !os(Windows)
    import Domain_Name_System
    import Domain_Name_System_IETF_RFC_3986
    import Domain_Name_System_ISO_9945
    import Either
    import IETF_RFC_1035
    import IETF_RFC_1123
    import IETF_RFC_3986
    import IETF_RFC_768
    import IETF_RFC_9110
    import IETF_RFC_9525
    import IO
    import IP_Address
    import Socket
    import Socket_Event
    import Socket_IP_Address
    import Stream
    import TLS
    import WebSocket

    extension WebSocket.Client {
        struct Endpoint: Sendable {
            let host: IETF.RFC.`3986`.URI.Host

            let port: IETF.RFC.`3986`.URI.Port

            let isSecure: Bool
        }
    }

    extension WebSocket.Client.Endpoint {
        typealias Reader = Either<Socket.Reader, TLS.Reader<Socket.Reader>>

        typealias Writer = Either<Socket.Writer, TLS.Writer<Socket.Writer>>

        init(_ address: IETF.RFC.`3986`.URI) throws(WebSocket.Client.Error) {
            guard let scheme = address.scheme, scheme == .ws || scheme == .wss, address.fragment == nil,
                let host = address.host, host != .registeredName(""), address.unheldPort == nil,
                let port = address.port ?? scheme.defaultPort
            else { throw .address }
            self.host = host
            self.port = port
            self.isSecure = scheme == .wss
        }

        func connect(by tls: TLS.Client) async throws(WebSocket.Client.Error) -> Stream.Duplex<Reader, Writer> {
            let socket = try await socket()
            guard isSecure else { return Stream.Duplex(reader: .left(socket.reader), writer: .left(socket.writer)) }
            let reference = try reference()
            let secure: TLS.Connection<Socket.Reader, Socket.Writer>
            do throws(TLS.Failure<Socket.Failure>) { secure = try await tls.connect(socket, to: reference) } catch {
                switch error {
                case .left: throw .lost
                case .right(let error): throw .secure(error)
                }
            }
            let stream = secure.stream
            return Stream.Duplex(reader: .right(stream.reader), writer: .right(stream.writer))
        }

        private func socket() async throws(WebSocket.Client.Error) -> Socket.Connection {
            let addresses: [IP.Address]
            do throws(Either<DNS.Resolver.Host.Error, DNS.Resolver.System.Failure>) {
                addresses = try await DNS.Resolver.System().addresses(of: host)
            } catch {
                switch error {
                case .left(.unsupportedAddressMechanism(let versionFlag)):
                    throw .unsupportedAddressMechanism(versionFlag: versionFlag)

                case .left(.domain), .right: throw .unresolved
                }
            }
            let io: IO<Socket.Capabilities>
            do throws(Socket.Failure) { io = try .platform() } catch { throw .unreachable }
            let port = IETF.RFC.`768`.Port(port.value)
            do throws(Socket.Unreachable) {
                return try await Socket.connect(toFirstOf: addresses.map { Socket.Address($0, port: port) }, io: io)
            } catch { throw .unreachable }
        }

        private func reference() throws(WebSocket.Client.Error) -> IETF.RFC.`9525`.Reference {
            switch host {
            case .ipv4(let address): return .ipv4(address)
            case .ipv6(let address): return .ipv6(address)
            case .ipvFuture(let literal): throw .unsupportedAddressMechanism(versionFlag: literal.versionFlag)

            case .registeredName(let name):
                do throws(IETF.RFC.`1123`.Domain.Error) { return .dns(try IETF.RFC.`1123`.Domain(name)) } catch { throw .address }
            }
        }
    }
#endif
