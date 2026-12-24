#if Client && !os(Windows)
    import Byte
    import IETF_RFC_3986
    import IETF_RFC_6455
    import IETF_RFC_9110
    import IETF_RFC_9112
    import Random
    import Stream
    import WebSocket

    extension WebSocket.Client {
        static func shake<Reader: Stream.Reader & ~Copyable, Writer: Stream.Writer & ~Copyable>(
            _ stream: consuming Stream.Duplex<Reader, Writer>,
            sending request: [Byte],
            for handshake: IETF.RFC.`6455`.Handshake
        ) async throws(Error) -> Opened<Reader, Writer> where Reader.End == Void, Writer.End == Void {
            var decoder = IETF.RFC.`9112`.Connection.Client.Decoder()
            decoder.expect(.get)
            var messages = Stream.Messages(stream.reader, decoder, limit: 131_072)
            var writer = stream.writer
            let subprotocol: IETF.RFC.`9110`.Token?
            do throws(Error) {
                do throws(Writer.Failure) { try await writer.write(request.span) } catch { throw .lost }
                let head = try await head(&messages)
                let response = IETF.RFC.`9110`.Message.Response<Never>(status: head.line.status, headers: head.headers)
                guard response.status == .switchingProtocols else { throw .refused(response.status, response.headers) }
                do throws(IETF.RFC.`6455`.Handshake.Error) { subprotocol = try handshake.subprotocol(in: response) } catch {
                    throw .handshake(error)
                }
            } catch {
                await writer.close()
                await messages.surrender().close()
                throw error
            }
            return Opened(stream: Stream.Duplex(reader: messages.surrender(), writer: writer), subprotocol: subprotocol)
        }

        static let reserved: Set<IETF.RFC.`9110`.Field.Name> = [
            .host, .upgrade, .connection, .contentLength, .transferEncoding, .webSocketKey, .webSocketVersion,
            .webSocketProtocol, .webSocketExtensions, .webSocketAccept,
        ]

        func handshake(
            with address: IETF.RFC.`3986`.URI,
            offering subprotocols: [IETF.RFC.`9110`.Token]
        ) throws(Error) -> IETF.RFC.`6455`.Handshake {
            guard let host = address.host, host != .registeredName(""), address.unheldPort == nil else { throw .address }
            let path: IETF.RFC.`3986`.URI.Path
            if let given = address.path, !given.isEmpty {
                path = given
            } else {
                do throws(IETF.RFC.`3986`.URI.Path.Error) { path = try IETF.RFC.`3986`.URI.Path("/") } catch { throw .address }
            }
            let port = address.port == address.scheme?.defaultPort ? nil : address.port
            let key = try key()
            do throws(IETF.RFC.`6455`.Handshake.Error) {
                return try IETF.RFC.`6455`.Handshake(
                    target: .origin(path: path, query: address.query),
                    host: IETF.RFC.`9110`.Host(host: host, port: port),
                    key: key,
                    subprotocols: subprotocols
                )
            } catch {
                throw .handshake(error)
            }
        }

        private func key() throws(Error) -> IETF.RFC.`6455`.Handshake.Key {
            var generator = masking
            var nonce = [UInt8](repeating: 0, count: 16)
            var span = nonce.mutableSpan
            var raw = span.mutableBytes
            do throws(Random.Error) { try generator.fill(&raw) } catch { throw .random(error) }
            guard let key = IETF.RFC.`6455`.Handshake.Key(nonce: nonce.map { Byte(bitPattern: $0) }) else { throw .handshake(.key) }
            return key
        }

        static func request(
            _ handshake: IETF.RFC.`6455`.Handshake,
            adding headers: IETF.RFC.`9110`.Message.Headers
        ) throws(Error) -> [Byte] {
            if let field = headers.first(where: { reserved.contains($0.name) }) { throw .field(field.name) }
            var request: IETF.RFC.`9110`.Message.Request<Never> = handshake.request()
            for field in headers { request.headers.append(field) }
            guard case .origin(let path, let query) = request.target else { throw .address }
            var bytes: [Byte] = []
            do throws(IETF.RFC.`9112`.Request.Head.Error) {
                let head = try IETF.RFC.`9112`.Request.Head(
                    line: IETF.RFC.`9112`.Request.Line(method: .get, target: .origin(path: path, query: query)),
                    framing: request.headers
                )
                try IETF.RFC.`9112`.Request.Head.coder.serialize(head, into: &bytes)
            } catch {
                throw .request(error)
            }
            return bytes
        }

        private static func head<Reader: Stream.Reader & ~Copyable>(
            _ messages: inout Stream.Messages<Reader, IETF.RFC.`9112`.Connection.Client.Decoder>
        ) async throws(Error) -> IETF.RFC.`9112`.Response.Head where Reader.End == Void {
            while true {
                let event: IETF.RFC.`9112`.Connection.Client.Decoder.Event?
                do throws(Stream.Messages<Reader, IETF.RFC.`9112`.Connection.Client.Decoder>.Failure) {
                    event = try await messages.next()
                } catch {
                    guard case .message(let failure) = error else { throw .lost }
                    throw .answer(failure)
                }
                guard case .head(let head) = event else { throw .lost }
                if head.line.status == .switchingProtocols || !head.line.status.isInformational { return head }
            }
        }
    }
#endif
