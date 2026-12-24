public import IETF_RFC_6455

extension WebSocket {
    public struct Messages: Sendable {
        let line: Line
    }
}

extension WebSocket.Messages: AsyncSequence {
    public typealias Element = IETF.RFC.`6455`.Message

    public typealias Failure = WebSocket.Failure

    public func makeAsyncIterator() -> Iterator { Iterator(line: line) }
}
