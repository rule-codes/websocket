import Byte
import Cardinal
import IETF_RFC_6455
import Stream
import Stream_Test_Support
import WebSocket

struct Peer: ~Copyable {
    typealias Frame = IETF.RFC.`6455`.Frame

    var reader: Stream.Memory.Reader

    var writer: Stream.Memory.Writer

    var frames: Frame.Reader

    init(_ stream: consuming Stream.Memory.Duplex, role: IETF.RFC.`6455`.Role = .client) {
        self.reader = stream.reader
        self.writer = stream.writer
        self.frames = Frame.Reader(role: role, maximum: .max)
    }

    mutating func send(_ bytes: [UInt8]) async throws {
        let bytes = bytes.map { Byte(bitPattern: $0) }
        try await writer.write(bytes.span)
    }

    mutating func send(_ frame: Frame) async throws {
        var bytes: [Byte] = []
        Frame.serialize(frame, into: &bytes)
        try await writer.write(bytes.span)
    }

    mutating func next() async throws -> Frame? {
        while true {
            if let frame = try frames.next() { return frame }
            if try await take() { return nil }
        }
    }

    mutating func take() async throws -> Bool {
        let scratch = UnsafeMutableBufferPointer<Byte>.allocate(capacity: 64)
        defer { unsafe scratch.deallocate() }
        var output = unsafe OutputSpan(buffer: scratch, initializedCount: 0)
        let end: Void?
        do throws(Stream.Memory.Failure) { end = try await reader.read(into: &output) } catch {
            _ = unsafe output.finalize(for: scratch)
            throw error
        }
        let count = unsafe output.finalize(for: scratch)
        frames.append(unsafe Array(UnsafeBufferPointer(rebasing: scratch[..<count])))
        return end != nil
    }

    mutating func code() async throws -> IETF.RFC.`6455`.CloseCode? {
        while let frame = try await next() {
            if frame.opcode == .close { return try IETF.RFC.`6455`.Close(payload: frame.payload).code }
        }
        return nil
    }
}

typealias Message = IETF.RFC.`6455`.Message

let mask = IETF.RFC.`6455`.MaskingKey(1, 2, 3, 4)

let quiet = WebSocket.Settings(heartbeat: nil)

func talk<Client, Server: Sendable>(
    capacity: Cardinal = 4096,
    settings: WebSocket.Settings = quiet,
    server: @Sendable (WebSocket.Connection) async throws -> Server,
    client: (WebSocket.Connection) async throws -> Client
) async throws -> (client: Client, server: Server) {
    let ends = Stream.Memory.pair(capacity: capacity)
    var end: Stream.Memory.Duplex? = ends.second
    async let served = serve(&end, settings, server)
    let answered = try await WebSocket.run(over: ends.first, as: .client(masking: Counting()), settings: settings, client)
    return (answered, try await served)
}

func serve<Value: Sendable>(
    _ end: inout Stream.Memory.Duplex?,
    _ settings: WebSocket.Settings,
    _ body: @Sendable (WebSocket.Connection) async throws -> Value
) async throws -> Value {
    guard let stream = end.take() else { throw Stream.Memory.Failure.closed }
    return try await WebSocket.run(over: stream, as: .server, settings: settings, body)
}

@Sendable func echo(_ connection: WebSocket.Connection) async throws -> IETF.RFC.`6455`.Closing {
    for try await message in connection.messages { try await connection.send(message) }
    return await connection.closing
}
