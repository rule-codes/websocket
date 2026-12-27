#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Byte
    import Stream
    import Testing
    import WebSocket

    private struct Closing: Stream.Reader {
        var frame: [Byte]

        mutating func read(into output: inout OutputSpan<Byte>) async throws(Never) -> Void? {
            guard !frame.isEmpty else { return () }
            for byte in frame { output.append(byte) }
            frame = []
            return nil
        }

        consuming func close() async {}
    }

    private struct Dropping: Stream.Writer {
        mutating func write(_ bytes: Span<Byte>) async throws(Never) {}

        consuming func finish(_ bytes: Span<Byte>, _ end: Void) async throws(Never) {}

        consuming func close() async {}
    }

    extension Allocations {
        static let webSocketClose = [0x88, 0x80, 0, 0, 0, 0].map { Byte(bitPattern: $0) }

        // CEILING: A connection is an actor with its gates and queue, three child tasks, a race against the clock at the close, and the buffers of its two halves.
        @Test(.timeLimit(.minutes(1)))
        func `WebSocket.run opens, answers a close and ends`() async {
            await Self.record("WebSocket.run(over:as:subprotocol:settings:clock:_:)", expected: 63) {
                let stream = Stream.Duplex(reader: Closing(frame: Self.webSocketClose), writer: Dropping())
                await WebSocket.run(over: stream, as: .server) { _ in }
            }
        }
    }
#endif
