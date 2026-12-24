import Clock_Concurrency
public import IETF_RFC_6455
public import IETF_RFC_9110

extension WebSocket {
    public struct Connection: Sendable {
        let line: Line

        let farewell: Duration

        let clock: any Clock.`Protocol`<Duration> & Sendable

        public let subprotocol: IETF.RFC.`9110`.Token?
    }
}

extension WebSocket.Connection {
    public var messages: WebSocket.Messages { WebSocket.Messages(line: line) }

    public var closing: IETF.RFC.`6455`.Closing {
        get async { await line.closing }
    }

    public func send(_ message: IETF.RFC.`6455`.Message) async throws(WebSocket.Failure) {
        try await line.send(message)
    }

    @discardableResult
    public func close(_ close: IETF.RFC.`6455`.Close = .normal) async -> IETF.RFC.`6455`.Closing {
        await line.leave(close)
        await wait(on: clock)
        if !Task.isCancelled, await !line.isOver { await line.end() }
        return await line.closing
    }

    private func wait(on clock: some Clock.`Protocol`<Duration>) async {
        do throws(Clock.Interruption<Never>) {
            try await clock.within(farewell) { () async throws(Never) in await line.over() }
        } catch {}
    }
}
