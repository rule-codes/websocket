import Async_Promise
import Byte
import Cardinal
import Clock_Concurrency
import IETF_RFC_6455
import Stream
import Stream_Test_Support
import Testing
import WebSocket

@Suite struct `WebSocket.Connection Tests` {
    typealias Closing = IETF.RFC.`6455`.Closing

    @Test
    func `large messages pass both ways at once`() async throws {
        let settings = WebSocket.Settings(fragment: 10_000, heartbeat: nil)
        let large = [Byte](repeating: Byte(bitPattern: 7), count: 200_000)
        let exchange: @Sendable (WebSocket.Connection) async throws -> [Message] = { connection in
            async let sent: Void = connection.send(.binary(large))
            var received: [Message] = []
            for try await message in connection.messages {
                received.append(message)
                break
            }
            try await sent
            return received
        }
        let (client, server) = try await talk(settings: settings, server: exchange, client: exchange)
        #expect(client == [.binary(large)])
        #expect(server == [.binary(large)])
    }

    @Test
    func `a send waits until the other side has taken the message`() async throws {
        let ends = Stream.Memory.pair(capacity: 16)
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let sent = Async.Gate()
        let settings = WebSocket.Settings(fragment: 100, heartbeat: nil)
        async let run: Void = serve(&end, settings) { connection in
            try await connection.send(.binary([Byte](repeating: Byte(0), count: 300)))
            sent.open()
        }
        #expect(try await peer.next()?.payload.count == 100)
        #expect(!sent.isOpen)
        #expect(try await peer.next()?.fin == false)
        #expect(!sent.isOpen)
        #expect(try await peer.next()?.fin == true)
        await sent.wait()
        #expect(try await peer.code() == .normalClosure)
        try await peer.send(.close(mask: mask))
        try await run
    }

    @Test
    func `a message whose last frame is on its way is sent, also when a close comes in`() async throws {
        let ends = Stream.Memory.pair(capacity: 16)
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let closed = Async.Gate()
        async let run: Void = serve(&end, quiet) { connection in
            async let sent: Void = connection.send(.binary([Byte](repeating: Byte(0), count: 100)))
            for try await _ in connection.messages {}
            closed.open()
            try await sent
        }
        #expect(try await !peer.take())
        try await peer.send(.close(mask: mask))
        await closed.wait()
        #expect(try await peer.next()?.payload.count == 100)
        #expect(try await peer.code() == .normalClosure)
        try await run
    }

    @Test
    func `a side that does not take its messages holds back the other`() async throws {
        let taking = Async.Gate()
        let sent = Async.Gate()
        let (_, received) = try await talk(
            capacity: 16,
            server: { connection in
                await taking.wait()
                #expect(!sent.isOpen)
                var count = 0
                for try await _ in connection.messages { count += 1 }
                return count
            },
            client: { connection in
                try await connection.send(.text("1"))
                try await connection.send(.text("2"))
                taking.open()
                for _ in 0..<20 { try await connection.send(.binary([Byte](repeating: Byte(0), count: 100))) }
                sent.open()
            }
        )
        #expect(received == 22)
    }

    @Test
    func `a ping is answered between the fragments of a message`() async throws {
        let ends = Stream.Memory.pair(capacity: 16)
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let settings = WebSocket.Settings(fragment: 100, heartbeat: nil)
        async let run: Void = serve(&end, settings) { connection in
            try await connection.send(.binary([Byte](repeating: Byte(0), count: 3000)))
        }
        #expect(try await peer.next()?.opcode == .binary)
        let payload = [Byte](utf8: "hello")
        try await peer.send(.ping(payload, mask: mask))
        var frames: [Peer.Frame] = []
        while let frame = try await peer.next(), frame.opcode != .close { frames.append(frame) }
        #expect(try frames.contains(.pong(payload)))
        #expect(frames.last?.fin == true && frames.last?.opcode == .continuation)
        try await peer.send(.close(mask: mask))
        try await run
    }

    @Test
    func `the code and the reason of a close arrive, and are answered`() async throws {
        let close = try IETF.RFC.`6455`.Close(.init(rawValue: 4001), reason: "tired")
        let (own, theirs) = try await talk(server: echo) { connection in await connection.close(close) }
        #expect(own.sent == close && own.received?.code == close.code && own.isClean)
        #expect(theirs.received == close)
    }

    @Test
    func `both sides may close at once`() async throws {
        let ready = Async.Gate()
        let (own, theirs) = try await talk(
            server: { connection in
                await ready.wait()
                return await connection.close(.away)
            },
            client: { connection in
                ready.open()
                return await connection.close()
            }
        )
        #expect(own.sent != nil && own.received != nil)
        #expect(theirs.sent != nil && theirs.received != nil)
    }

    @Test(arguments: [16, 4096] as [Cardinal])
    func `a close without an answer ends at its limit`(capacity: Cardinal) async throws {
        let ends = Stream.Memory.pair(capacity: capacity)
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let clock = Stepped()
        let started = Async.Gate()
        async let run = Self.close(&end, after: started, on: clock)
        #expect(try await !peer.take())
        started.open()
        if capacity > 100 { #expect(try await peer.code() == .normalClosure) }
        await clock.step()
        let (closing, failure) = try await run
        #expect(closing.ended && !closing.isClean && closing.code == .abnormalClosure)
        #expect(failure == (capacity < 100 ? .lost : nil))
        _ = consume peer
    }

    private static func close(
        _ end: inout Stream.Memory.Duplex?,
        after started: Async.Gate,
        on clock: Stepped
    ) async throws -> (Closing, WebSocket.Failure?) {
        await WebSocket.run(over: end.take()!, as: .server, settings: quiet, clock: clock) { connection in
            let sent = Task { () -> WebSocket.Failure? in
                do throws(WebSocket.Failure) {
                    try await connection.send(.binary([Byte](repeating: Byte(0), count: 100)))
                    return nil
                } catch {
                    return error
                }
            }
            await started.wait()
            let closing = await connection.close()
            return (closing, await sent.value)
        }
    }

    @Test(arguments: [.seconds(Int64.max), Duration(attoseconds: .max)])
    func `a heartbeat and a farewell without a limit carry a connection to its close`(endless: Duration) async throws {
        let settings = WebSocket.Settings(heartbeat: .init(interval: endless, patience: endless), farewell: endless)
        let (own, theirs) = try await talk(settings: settings, server: echo) { connection in await connection.close() }
        #expect(own.isClean && own.code == .normalClosure)
        #expect(theirs.code == .normalClosure)
    }

    @Test
    func `what comes in after a close has reached its limit changes nothing`() async throws {
        let ends = Stream.Memory.pair()
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let clock = Stepped()
        let closed = Async.Gate()
        let heard = Async.Gate()
        async let run = Self.close(&end, closed, until: heard, on: clock)
        #expect(try await peer.code() == .normalClosure)
        await clock.step()
        await closed.wait()
        try await peer.send(.close(mask: mask))
        try await peer.send([0xC1, 0x80])
        await #expect(throws: Stream.Memory.Failure.closed) { while true { try await peer.send([0]) } }
        heard.open()
        let (closing, failure) = await run
        #expect(closing.ended && closing.received == nil && closing.code == .abnormalClosure)
        #expect(failure == .closed)
    }

    private static func close(
        _ end: inout Stream.Memory.Duplex?,
        _ closed: Async.Gate,
        until heard: Async.Gate,
        on clock: Stepped
    ) async -> (Closing, WebSocket.Failure?) {
        await WebSocket.run(over: end.take()!, as: .server, settings: quiet, clock: clock) { connection in
            await connection.close()
            closed.open()
            await heard.wait()
            do throws(WebSocket.Failure) { try await connection.send(.text("late")) } catch { return (await connection.closing, error) }
            return (await connection.closing, nil)
        }
    }

    @Test
    func `a close passes over the messages nobody took`() async throws {
        let ends = Stream.Memory.pair(capacity: 16)
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let filled = Async.Gate()
        async let run = serve(&end, quiet) { connection in
            await filled.wait()
            return await connection.close()
        }
        for _ in 0..<3 { try await peer.send(.binary([Byte](repeating: Byte(0), count: 10), mask: mask)) }
        filled.open()
        #expect(try await peer.code() == .normalClosure)
        try await peer.send(.close(mask: mask))
        let closing = try await run
        #expect(closing.sent == .normal && closing.received != nil)
    }

    @Test
    func `a send that is under way when a close comes in is told that the connection is closed`() async throws {
        let ends = Stream.Memory.pair(capacity: 16)
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let settings = WebSocket.Settings(fragment: 100, heartbeat: nil)
        let told = Async.Gate()
        async let run: Void = serve(&end, settings) { connection in
            await #expect(throws: WebSocket.Failure.closed) {
                try await connection.send(.binary([Byte](repeating: Byte(0), count: 300)))
            }
            told.open()
        }
        #expect(try await peer.next()?.fin == false)
        try await peer.send(.close(mask: mask))
        await told.wait()
        #expect(try await peer.code() == .normalClosure)
        try await run
    }

    @Test
    func `of the pings that wait for an answer the newest 32 get one`() async throws {
        let ends = Stream.Memory.pair(capacity: 16)
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let heard = Async.Gate()
        async let run: Void = serve(&end, quiet) { connection in
            async let sent: Void = connection.send(.binary([Byte](repeating: Byte(0), count: 300)))
            for try await _ in connection.messages { break }
            heard.open()
            try await sent
        }
        #expect(try await !peer.take())
        for number in 0..<40 as Range<UInt8> { try await peer.send(.ping([Byte(bitPattern: number)], mask: mask)) }
        try await peer.send(.text("all", mask: mask))
        await heard.wait()
        #expect(try await peer.next()?.opcode == .binary)
        var answered: [UInt8] = []
        while let frame = try await peer.next(), frame.opcode == .pong { answered += frame.payload.map(\.bitPattern) }
        #expect(answered == Array(8..<40))
        try await peer.send(.close(mask: mask))
        try await run
    }

    @Test
    func `nothing is sent after a close`() async throws {
        _ = try await talk(server: echo) { connection in
            await connection.close()
            await #expect(throws: WebSocket.Failure.closed) { try await connection.send(.text("late")) }
        }
    }

    @Test
    func `a send that is cancelled while it waits sends nothing and leaves the connection whole`() async throws {
        let ends = Stream.Memory.pair(capacity: 16)
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let cancelled = Async.Gate()
        async let run: Void = serve(&end, quiet) { connection in
            async let first: Void = connection.send(.binary([Byte](repeating: Byte(0), count: 300)))
            let second = Task { try await connection.send(.text("never")) }
            second.cancel()
            await #expect(throws: WebSocket.Failure.cancelled) { try await second.value }
            cancelled.open()
            try await first
            try await connection.send(.text("after"))
        }
        await cancelled.wait()
        #expect(try await peer.next()?.payload.count == 300)
        #expect(try await peer.next() == .text("after"))
        #expect(try await peer.code() == .normalClosure)
        try await peer.send(.close(mask: mask))
        try await run
    }

    @Test
    func `cancelling the task ends the connection without waiting`() async throws {
        let ends = Stream.Memory.pair()
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let started = Async.Gate()
        await withThrowingTaskGroup(of: Void.self) { group in
            var taken = end.take()
            let latch = Holder(taken.take()!)
            group.addTask {
                try await latch.serve { connection in
                    started.open()
                    for try await _ in connection.messages {}
                }
            }
            await started.wait()
            group.cancelAll()
            await #expect(throws: WebSocket.Failure.cancelled) { try await group.next() }
        }
        await #expect(throws: Stream.Memory.Failure.cut) { try await peer.next() }
    }

    actor Holder {
        var end: Stream.Memory.Duplex?

        init(_ end: consuming Stream.Memory.Duplex) { self.end = consume end }

        func serve(_ body: @Sendable (WebSocket.Connection) async throws -> Void) async throws {
            try await WebSocket.run(over: end.take()!, as: .server, settings: quiet, body)
        }
    }
}
