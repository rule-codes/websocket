import Async_Promise
import Byte
import IETF_RFC_6455
import Stream
import Stream_Test_Support
import Testing
import WebSocket

@Suite struct `WebSocket.Messages Tests` {
    typealias Violation = IETF.RFC.`6455`.Violation

    static let faults: [([UInt8], Violation)] = [
        ([0xC1, 0x80], .reservedBits),
        ([0x83, 0x80], .opcode(.init(rawValue: 3))),
        ([0x09, 0x80], .fragmentedControl),
        ([0x89, 0xFE], .controlLength),
        ([0x82, 0xFE, 0x00, 0x05], .lengthForm),
        ([0x81, 0x00], .unmasked),
        ([0x82, 0xFE, 0x03, 0xE9], .frameLength(1001)),
        ([0x80, 0x80, 0, 0, 0, 0], .continuation),
        ([0x01, 0x80, 0, 0, 0, 0, 0x81, 0x80, 0, 0, 0, 0], .interleaved),
        ([0x81, 0x81, 0, 0, 0, 0, 0xFF], .text),
        ([0x88, 0x81, 0, 0, 0, 0, 0x03], .closeLength),
        ([0x88, 0x82, 0, 0, 0, 0, 0x03, 0xED], .closeCode(.noStatusReceived)),
        ([0x88, 0x83, 0, 0, 0, 0, 0x03, 0xE8, 0xFF], .closeReason),
    ]

    @Test(arguments: faults)
    func `a fault ends the messages and is told to the other side with its code`(bytes: [UInt8], violation: Violation) async throws {
        let ends = Stream.Memory.pair()
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let settings = WebSocket.Settings(frame: 1000, message: 1500, heartbeat: nil)
        async let run: Void = serve(&end, settings) { connection in
            await #expect(throws: WebSocket.Failure.violation(violation)) { for try await _ in connection.messages {} }
            await #expect(throws: WebSocket.Failure.violation(violation)) { try await connection.send(.text("late")) }
        }
        try await peer.send(bytes)
        #expect(try await peer.code() == violation.code)
        #expect(try await peer.next() == nil)
        try await run
    }

    @Test
    func `a message over its limit is refused, in frames that keep to theirs`() async throws {
        let settings = WebSocket.Settings(frame: 1000, message: 1500, fragment: 1000, heartbeat: nil)
        let (failure, _) = try await talk(
            settings: settings,
            server: { connection in
                await #expect(throws: WebSocket.Failure.violation(.messageLength(2000))) { for try await _ in connection.messages {} }
            },
            client: { connection in
                try await connection.send(.binary([Byte](repeating: Byte(0), count: 1500)))
                do {
                    try await connection.send(.binary([Byte](repeating: Byte(0), count: 2000)))
                    for try await _ in connection.messages {}
                } catch WebSocket.Failure.closed {}
                return await connection.closing.received?.code
            }
        )
        #expect(failure == .messageTooLarge)
    }

    @Test
    func `the messages end with a loss when the other side goes away without closing`() async throws {
        let ends = Stream.Memory.pair()
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        async let run = serve(&end, quiet) { connection in
            var received: [Message] = []
            await #expect(throws: WebSocket.Failure.lost) {
                for try await message in connection.messages { received.append(message) }
            }
            await #expect(throws: WebSocket.Failure.lost) { try await connection.send(.text("late")) }
            return (received, await connection.closing.code)
        }
        try await peer.send(.text("last", mask: mask))
        _ = consume peer
        let (received, code) = try await run
        #expect(received == [.text("last")])
        #expect(code == .abnormalClosure)
    }

    @Test
    func `a read that is cancelled leaves the connection whole`() async throws {
        let (received, _) = try await talk(server: echo) { connection in
            let read = Task { for try await _ in connection.messages {} }
            read.cancel()
            await #expect(throws: WebSocket.Failure.cancelled) { try await read.value }
            try await connection.send(.text("on"))
            for try await message in connection.messages { return message as Message? }
            return nil
        }
        #expect(received == .text("on"))
    }

    @Test
    func `fragments with a ping between them are one message`() async throws {
        let ends = Stream.Memory.pair()
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        async let run = serve(&end, quiet) { connection in
            var received: [Message] = []
            var messages = connection.messages.makeAsyncIterator()
            while let message = try await messages.next() { received.append(message) }
            return received
        }
        try await peer.send(Peer.Frame(fin: false, opcode: .text, mask: mask, payload: [Byte](utf8: "one ")))
        try await peer.send(.ping([], mask: mask))
        try await peer.send(Peer.Frame(opcode: .continuation, mask: mask, payload: [Byte](utf8: "message")))
        #expect(try await peer.next() == .pong([]))
        try await peer.send(.close(mask: mask))
        #expect(try await peer.code() == .normalClosure)
        #expect(try await run == [.text("one message")])
    }
}
