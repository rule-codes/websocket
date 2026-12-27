#if Client && !os(Windows)
    import Async_Promise
    import Byte
    import Stream
    import Stream_Test_Support

    extension Watched {
        struct Reader: Stream.Reader, ~Copyable {
            var below: Stream.Memory.Reader

            let closed: Async.Gate

            mutating func read(into output: inout OutputSpan<Byte>) async throws(Stream.Memory.Failure) -> Void? {
                try await below.read(into: &output)
            }

            consuming func close() async {
                await below.close()
                closed.open()
            }
        }
    }
#endif
