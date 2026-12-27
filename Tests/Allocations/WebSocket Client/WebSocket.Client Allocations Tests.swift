#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Byte
    import Either
    import Random
    import Stream
    import TLS
    import Testing
    import WebSocket
    import WebSocket_Client

    private struct Answer: Stream.Reader {
        var pieces: [[Byte]]

        mutating func read(into output: inout OutputSpan<Byte>) async throws(Never) -> Void? {
            guard let piece = pieces.popLast() else { return () }
            for byte in piece { output.append(byte) }
            return nil
        }

        consuming func close() async {}
    }

    private struct Dropping: Stream.Writer {
        mutating func write(_ bytes: Span<Byte>) async throws(Never) {}

        consuming func finish(_ bytes: Span<Byte>, _ end: Void) async throws(Never) {}

        consuming func close() async {}
    }

    private struct Zeros: Random.Generator {
        mutating func fill(_ bytes: inout MutableRawSpan) throws(Random.Error) {}
    }

    extension Allocations {
        static let webSocketHead = [Byte](
            utf8: "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ICX+Yqv66kxgM0FcWaLWlFLwTAI=\r\n\r\n"
        )

        static let webSocketClient = WebSocket.Client(tls: TLS.Client(verification: .trusted(TLS.Trust(anchors: []))), masking: Zeros())

        // CEILING: The request and the answer are texts and fields of their own, before the connection makes what WebSocket.run makes.
        @Test(.timeLimit(.minutes(1)))
        func `WebSocket.Client.open shakes hands, answers a close and ends`() async {
            await Self.record("WebSocket.Client.open(_:over:headers:subprotocols:_:)", expected: 139) {
                let answer = Answer(pieces: [[0x88, 0].map { Byte(bitPattern: $0) }, Self.webSocketHead])
                do throws(Either<WebSocket.Client.Error, Never>) {
                    try await Self.webSocketClient.open(
                        .init(unchecked: "ws://example.com"),
                        over: Stream.Duplex(reader: answer, writer: Dropping())
                    ) { _ in }
                } catch { Issue.record(error) }
            }
        }
    }
#endif
