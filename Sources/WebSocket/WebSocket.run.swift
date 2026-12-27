public import Clock_Concurrency
import IETF_RFC_6455
public import IETF_RFC_9110
public import Stream

extension WebSocket {
    public static func run<
        Reader: Stream.Reader & Sendable & ~Copyable,
        Writer: Stream.Writer & Sendable & ~Copyable,
        Value,
        Fault: Swift.Error
    >(
        over stream: consuming Stream.Duplex<Reader, Writer>,
        as side: Side,
        subprotocol: IETF.RFC.`9110`.Token? = nil,
        settings: Settings = Settings(),
        clock: some Clock.`Protocol`<Duration> & Sendable = ContinuousClock(),
        _ body: (Connection) async throws(Fault) -> Value
    ) async throws(Fault) -> Value where Reader.End == Void, Writer.End == Void {
        let line = Line(side: side, fragment: UInt64(UInt(settings.fragment)))
        let connection = Connection(line: line, farewell: settings.farewell, clock: clock, subprotocol: subprotocol)
        var reader: Reader? = stream.reader
        var writer: Writer? = stream.writer
        let result: Result<Value, Fault>
        do {
            async let _: Void = line.read(&reader, settings: settings)
            async let _: Void = line.write(&writer)
            async let _: Void = line.beat(settings.heartbeat, clock: clock)
            do throws(Fault) {
                result = .success(try await body(connection))
                await connection.close(.normal)
            } catch {
                result = .failure(error)
                await connection.close(.plain(.internalError))
            }
        }
        switch result {
        case .success(let value): return value
        case .failure(let error): throw error
        }
    }
}
