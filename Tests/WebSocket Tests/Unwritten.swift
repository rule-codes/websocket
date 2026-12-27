import Byte
import Stream
import Stream_Test_Support

struct Unwritten: Stream.Writer {
    mutating func write(_ bytes: Span<Byte>) async throws(Stream.Memory.Failure) { throw .closed }

    consuming func finish(_ bytes: Span<Byte>, _ end: Void) async throws(Stream.Memory.Failure) {}

    consuming func close() async {}
}
