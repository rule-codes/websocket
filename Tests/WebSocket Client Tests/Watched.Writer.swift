#if Client && !os(Windows)
    import Async_Promise
    import Byte
    import Stream
    import Stream_Test_Support

    extension Watched {
        struct Writer: Stream.Writer, ~Copyable {
            var below: Stream.Memory.Writer

            let closed: Async.Gate

            mutating func write(_ bytes: Span<Byte>) async throws(Stream.Memory.Failure) { try await below.write(bytes) }

            consuming func finish(_ bytes: Span<Byte>, _ end: Void) async throws(Stream.Memory.Failure) {
                try await below.finish(bytes, end)
            }

            consuming func close() async {
                await below.close()
                closed.open()
            }
        }
    }
#endif
