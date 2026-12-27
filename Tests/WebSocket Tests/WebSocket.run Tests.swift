import Async_Promise
import Byte
import Cardinal
import Clock_Concurrency
import IETF_RFC_6455
import Random
import Stream
import Stream_Test_Support
import Testing
import WebSocket

@Suite struct `WebSocket.run Tests` {
    struct Broken: Swift.Error {}

    @Test(arguments: [1, 4096] as [Cardinal])
    func `a client and a server exchange messages in order`(capacity: Cardinal) async throws {
        let sent: [Message] = [.text("één"), .binary([Byte(0), Byte(255)]), .text(""), .binary([])]
        let (received, closing) = try await talk(capacity: capacity, server: echo) { connection in
            var received: [Message] = []
            for message in sent {
                try await connection.send(message)
                for try await answer in connection.messages {
                    received.append(answer)
                    break
                }
            }
            return received
        }
        #expect(received == sent)
        #expect(closing.code == .normalClosure)
    }

    @Test
    func `the end of the client's function closes in order`() async throws {
        let (own, theirs) = try await talk(server: echo) { connection in await connection.close(.away) }
        #expect(own.isClean && own.code == .goingAway)
        #expect(theirs.code == .goingAway)
    }

    @Test
    func `a function that throws closes with an internal error and its error comes out`() async throws {
        let ends = Stream.Memory.pair()
        var end: Stream.Memory.Duplex? = ends.second
        async let served = serve(&end, quiet, echo)
        var isBroken = false
        do {
            try await WebSocket.run(over: ends.first, as: .client(masking: Counting()), settings: quiet) { _ in throw Broken() }
        } catch is Broken {
            isBroken = true
        }
        #expect(isBroken)
        #expect(try await served.code == .internalError)
    }

    @Test
    func `a client masks each frame with the next bytes of its generator`() async throws {
        let ends = Stream.Memory.pair()
        var peer = Peer(ends.second, role: .server)
        var end: Stream.Memory.Duplex? = ends.first
        async let run: Void = client(&end)
        #expect(try await peer.next() == .text("a", mask: .init(1, 2, 3, 4)))
        #expect(try await peer.next() == .text("b", mask: .init(5, 6, 7, 8)))
        #expect(try await peer.next()?.opcode == .close)
        try await peer.send(.close())
        try await peer.writer.finish()
        try await run
    }

    private func client(_ end: inout Stream.Memory.Duplex?) async throws {
        try await WebSocket.run(over: end.take()!, as: .client(masking: Counting()), settings: quiet) { connection in
            try await connection.send(.text("a"))
            try await connection.send(.text("b"))
        }
    }

    @Test
    func `a server masks nothing`() async throws {
        let ends = Stream.Memory.pair()
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        async let run: Void = serve(&end, quiet) { connection in try await connection.send(.text("a")) }
        #expect(try await peer.next() == .text("a"))
        #expect(try await peer.code() == .normalClosure)
        try await peer.send(.close(mask: mask))
        try await run
    }

    @Test
    func `a generator that fails ends the connection with its error`() async throws {
        let ends = Stream.Memory.pair()
        let peer = Peer(ends.second, role: .server)
        _ = await WebSocket.run(over: ends.first, as: .client(masking: Exhausted()), settings: quiet) { connection in
            await #expect(throws: WebSocket.Failure.random(.entropyNotReady)) { try await connection.send(.text("a")) }
        }
        _ = consume peer
    }

    @Test
    func `a generator that fails while a fault is told ends the connection at once with the fault`() async throws {
        let ends = Stream.Memory.pair()
        var peer = Peer(ends.second, role: .server)
        try await peer.send([0xC1, 0x00])
        let clock = Clock.Test()
        let closing = await WebSocket.run(over: ends.first, as: .client(masking: Exhausted()), settings: quiet, clock: clock) { connection in
            await #expect(throws: WebSocket.Failure.violation(.reservedBits)) { for try await _ in connection.messages {} }
            return await connection.close()
        }
        #expect(closing.ended && closing.sent == nil)
        _ = consume peer
    }

    @Test
    func `a stream that fails at its finish has still closed in order`() async throws {
        let ends = Stream.Memory.pair()
        var peer = Peer(ends.second)
        try await peer.send(.close(mask: mask))
        let stream = Stream.Duplex(reader: ends.first.reader, writer: Unfinished(below: ends.first.writer))
        let closing = await WebSocket.run(over: stream, as: .server, settings: quiet) { connection in await connection.close() }
        #expect(closing.sent != nil && closing.received != nil)
        #expect(try await peer.code() == .normalClosure)
    }

    @Test
    func `a connection that is lost closes both halves of its stream`() async throws {
        let ends = Stream.Memory.pair()
        await ends.second.close()
        let (reader, writer) = (Async.Gate(), Async.Gate())
        let stream = Stream.Duplex(
            reader: Watched.Reader(below: ends.first.reader, closed: reader),
            writer: Watched.Writer(below: ends.first.writer, closed: writer)
        )
        await WebSocket.run(over: stream, as: .server, settings: quiet) { connection in
            _ = await #expect(throws: WebSocket.Failure.lost) { for try await _ in connection.messages {} }
        }
        #expect(reader.isOpen && writer.isOpen)
    }

    @Test
    func `a stream that no longer takes bytes ends the connection, also when it still gives them`() async throws {
        let ends = Stream.Memory.pair()
        let peer = Peer(ends.second)
        let stream = Stream.Duplex(reader: ends.first.reader, writer: Unwritten())
        await WebSocket.run(over: stream, as: .server, settings: quiet) { connection in
            await #expect(throws: WebSocket.Failure.lost) { try await connection.send(.text("a")) }
            _ = await #expect(throws: WebSocket.Failure.lost) { for try await _ in connection.messages {} }
        }
        _ = consume peer
    }
}
