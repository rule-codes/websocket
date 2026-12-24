#if Client && !os(Windows)
    import Byte
    import IETF_RFC_6455
    import Stream
    import WebSocket

    struct Head: Stream.Decoder, Sendable {
        mutating func decode(_ input: Span<Byte>) -> sending Stream.Decoded<String> {
            let text = String(decoding: input.indices.map { input[$0].bitPattern }, as: UTF8.self)
            guard let end = text.firstRange(of: "\r\n\r\n") else { return .more(consumed: 0) }
            return .message(String(text[..<end.lowerBound]), consumed: text[..<end.upperBound].utf8.count)
        }

        mutating func end(_ rest: Span<Byte>) -> sending String? { nil }
    }

    struct Answering<Reader: Stream.Reader & Sendable & ~Copyable, Writer: Stream.Writer & Sendable & ~Copyable>: ~Copyable
    where Reader.End == Void, Writer.End == Void {
        var messages: Stream.Messages<Reader, Head>

        var writer: Writer

        init(_ stream: consuming Stream.Duplex<Reader, Writer>) {
            self.messages = Stream.Messages(stream.reader, Head(), limit: 65_536)
            self.writer = stream.writer
        }

        mutating func write(_ text: String) async throws {
            try await writer.write([Byte](utf8: text).span)
        }

        mutating func accept(adding: String = "", then bytes: [UInt8] = []) async throws -> String {
            let head = try await messages.next() ?? ""
            let key = head.split(separator: "\r\n").first { $0.hasPrefix("Sec-WebSocket-Key: ") }?.dropFirst(19) ?? ""
            let accept = IETF.RFC.`6455`.Handshake.Key(String(key))?.accept ?? ""
            let text =
                "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: \(accept)\r\n\(adding)\r\n"
            try await writer.write(([Byte](utf8: text) + bytes.map { Byte(bitPattern: $0) }).span)
            return head
        }

        consuming func echo() async throws {
            let settings = WebSocket.Settings(heartbeat: nil)
            try await WebSocket.run(over: Stream.Duplex(reader: messages.surrender(), writer: writer), as: .server, settings: settings) { connection in
                for try await message in connection.messages { try await connection.send(message) }
            }
        }
    }
#endif
