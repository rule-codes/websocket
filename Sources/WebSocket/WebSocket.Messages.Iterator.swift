public import IETF_RFC_6455

extension WebSocket.Messages {
    public struct Iterator {
        let line: WebSocket.Line
    }
}

extension WebSocket.Messages.Iterator: AsyncIteratorProtocol {
    public mutating func next() async throws(WebSocket.Failure) -> IETF.RFC.`6455`.Message? {
        try await line.next()
    }

    public mutating func next(
        isolation actor: isolated (any Actor)?
    ) async throws(WebSocket.Failure) -> IETF.RFC.`6455`.Message? {
        try await line.next()
    }
}

extension WebSocket.Messages.Iterator: Swift.Sendable {}
