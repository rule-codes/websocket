#if Client && !os(Windows)
    public import Clock_Concurrency
    public import Either
    public import IETF_RFC_3986
    import IETF_RFC_6455
    public import IETF_RFC_9110
    internal import Kernel
    public import Random
    public import Stream
    public import TLS
    public import WebSocket

    extension WebSocket {
        public struct Client: Sendable {
            public var tls: TLS.Client

            public var settings: Settings

            public var opening: Duration

            public let masking: any Random.Generator

            public let clock: any Clock.`Protocol`<Duration> & Sendable

            public init(
                tls: TLS.Client,
                settings: Settings = Settings(),
                opening: Duration = .seconds(30),
                masking: some Random.Generator = Random.System(),
                clock: some Clock.`Protocol`<Duration> & Sendable = ContinuousClock()
            ) {
                self.tls = tls
                self.settings = settings
                self.opening = opening
                self.masking = masking
                self.clock = clock
            }
        }
    }

    extension WebSocket.Client {
        public func open<Value, Fault: Swift.Error>(
            _ address: IETF.RFC.`3986`.URI,
            headers: IETF.RFC.`9110`.Message.Headers = [],
            subprotocols: [IETF.RFC.`9110`.Token] = [],
            _ body: (WebSocket.Connection) async throws(Fault) -> Value
        ) async throws(Either<WebSocket.Client.Error, Fault>) -> Value {
            let opened: Opened<Endpoint.Reader, Endpoint.Writer>
            do throws(Error) {
                let endpoint = try Endpoint(address)
                let handshake = try handshake(with: address, offering: subprotocols)
                let request = try Self.request(handshake, adding: headers)
                opened = try await within(clock) { () async throws(Error) in
                    try await Self.shake(try await endpoint.open(by: tls), sending: request, for: handshake)
                }
            } catch {
                throw .left(error)
            }
            return try await converse(opened, on: clock, body)
        }

        public func open<
            Reader: Stream.Reader & Sendable & ~Copyable,
            Writer: Stream.Writer & Sendable & ~Copyable,
            Value,
            Fault: Swift.Error
        >(
            _ address: IETF.RFC.`3986`.URI,
            over stream: consuming Stream.Duplex<Reader, Writer>,
            headers: IETF.RFC.`9110`.Message.Headers = [],
            subprotocols: [IETF.RFC.`9110`.Token] = [],
            _ body: (WebSocket.Connection) async throws(Fault) -> Value
        ) async throws(Either<WebSocket.Client.Error, Fault>) -> Value where Reader.End == Void, Writer.End == Void {
            let opened: Opened<Reader, Writer>
            var stream: Stream.Duplex<Reader, Writer>? = consume stream
            do throws(Error) {
                let handshake = try handshake(with: address, offering: subprotocols)
                let request = try Self.request(handshake, adding: headers)
                opened = try await within(clock) { () async throws(Error) in
                    guard let stream = stream.take() else { throw .lost }
                    return try await Self.shake(stream, sending: request, for: handshake)
                }
            } catch {
                throw .left(error)
            }
            return try await converse(opened, on: clock, body)
        }

        private func within<Value: ~Copyable>(
            _ clock: some Clock.`Protocol`<Duration>,
            _ work: () async throws(Error) -> Value
        ) async throws(Error) -> Value {
            do throws(Clock.Interruption<Error>) { return try await clock.within(clock.deadline(in: opening), work) } catch {
                switch error {
                case .expired: throw .expired
                case .failed(let error): throw error
                }
            }
        }

        private func converse<
            Reader: Stream.Reader & Sendable & ~Copyable,
            Writer: Stream.Writer & Sendable & ~Copyable,
            Value,
            Fault: Swift.Error
        >(
            _ opened: consuming Opened<Reader, Writer>,
            on clock: some Clock.`Protocol`<Duration> & Sendable,
            _ body: (WebSocket.Connection) async throws(Fault) -> Value
        ) async throws(Either<WebSocket.Client.Error, Fault>) -> Value where Reader.End == Void, Writer.End == Void {
            let subprotocol = opened.subprotocol
            do throws(Fault) {
                return try await WebSocket.run(
                    over: opened.stream,
                    as: .client(masking: masking),
                    subprotocol: subprotocol,
                    settings: settings,
                    clock: clock,
                    body
                )
            } catch {
                throw .right(error)
            }
        }
    }
#endif
