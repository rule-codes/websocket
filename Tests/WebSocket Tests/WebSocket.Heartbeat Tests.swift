import Async_Promise
import Clock_Concurrency
import IETF_RFC_6455
import Stream
import Stream_Test_Support
import Testing
import WebSocket

@Suite struct `WebSocket.Heartbeat Tests` {
    static let settings = WebSocket.Settings(heartbeat: .init(interval: .seconds(30), patience: .seconds(10)))

    private func run(
        _ end: inout Stream.Memory.Duplex?,
        on clock: Stepped,
        settings: WebSocket.Settings = settings
    ) async -> WebSocket.Failure? {
        await WebSocket.run(over: end.take()!, as: .server, settings: settings, clock: clock) { connection in
            do throws(WebSocket.Failure) {
                for try await _ in connection.messages {}
                return nil
            } catch {
                return error
            }
        }
    }

    @Test
    func `a ping without an answer ends the connection`() async throws {
        let ends = Stream.Memory.pair()
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let clock = Stepped()
        async let failure = run(&end, on: clock)
        await clock.step()
        #expect(try await peer.next() == .ping([]))
        await clock.step()
        #expect(await failure == .silent)
        #expect(clock.now == Clock.Test().now.advanced(by: .seconds(40)))
    }

    @Test
    func `a ping with an answer keeps the connection, and the next follows`() async throws {
        let ends = Stream.Memory.pair()
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let clock = Stepped()
        async let failure = run(&end, on: clock)
        await clock.step()
        #expect(try await peer.next() == .ping([]))
        try await peer.send(.pong([], mask: mask))
        try await peer.send(.ping([], mask: mask))
        #expect(try await peer.next() == .pong([]))
        while clock.now < Clock.Test().now.advanced(by: .seconds(60)) { await clock.step() }
        #expect(try await peer.next() == .ping([]))
        try await peer.send(.close(mask: mask))
        #expect(try await peer.code() == .normalClosure)
        #expect(await failure == nil)
    }

    @Test
    func `a heartbeat without a limit to its patience waits for the answer`() async throws {
        let ends = Stream.Memory.pair()
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let clock = Stepped()
        let settings = WebSocket.Settings(heartbeat: .init(interval: .seconds(30), patience: Duration(attoseconds: .max)))
        async let failure = run(&end, on: clock, settings: settings)
        await clock.step()
        #expect(try await peer.next() == .ping([]))
        try await peer.send(.pong([], mask: mask))
        await clock.step()
        #expect(clock.now == Clock.Test().now.advanced(by: .seconds(60)))
        #expect(try await peer.next() == .ping([]))
        try await peer.send(.close(mask: mask))
        #expect(try await peer.code() == .normalClosure)
        #expect(await failure == nil)
    }

    @Test
    func `a connection that is closing is not pinged`() async throws {
        let ends = Stream.Memory.pair()
        var peer = Peer(ends.second)
        var end: Stream.Memory.Duplex? = ends.first
        let clock = Stepped()
        let leaving = Async.Gate()
        async let run: Void = Self.leave(&end, after: leaving, on: clock)
        let beat = await clock.deadline()
        leaving.open()
        #expect(try await peer.next()?.opcode == .close)
        let farewell = await clock.deadline()
        #expect(beat < farewell)
        await clock.base.advance(to: beat)
        await clock.base.advance(to: farewell)
        #expect(try await peer.next() == nil)
        await run
    }

    private static func leave(_ end: inout Stream.Memory.Duplex?, after leaving: Async.Gate, on clock: Stepped) async {
        let settings = WebSocket.Settings(heartbeat: .init(interval: .seconds(3), patience: .seconds(1)), farewell: .seconds(5))
        await WebSocket.run(over: end.take()!, as: .server, settings: settings, clock: clock) { _ in await leaving.wait() }
    }
}
