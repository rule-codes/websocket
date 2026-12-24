import Byte
import IETF_RFC_6455
import Stream

extension WebSocket {
    struct Decoder: Sendable {
        var frames: IETF.RFC.`6455`.Frame.Reader

        var messages: IETF.RFC.`6455`.Message.Reader

        init(role: IETF.RFC.`6455`.Role, settings: Settings) {
            self.frames = IETF.RFC.`6455`.Frame.Reader(role: role, maximum: UInt64(UInt(settings.frame)))
            self.messages = IETF.RFC.`6455`.Message.Reader(maximum: UInt64(UInt(settings.message)))
        }
    }
}

extension WebSocket.Decoder: Stream.Decoder {
    mutating func decode(
        _ input: Span<Byte>
    ) throws(IETF.RFC.`6455`.Violation) -> sending Stream.Decoded<IETF.RFC.`6455`.Event?> {
        if !input.isEmpty { frames.append(input.withUnsafeBufferPointer { unsafe Array($0) }) }
        while let frame = try frames.next() {
            if let event = try messages.read(frame) { return .message(event, consumed: input.count) }
        }
        return input.isEmpty ? .more(consumed: 0) : .message(nil, consumed: input.count)
    }

    mutating func end(_ rest: Span<Byte>) throws(IETF.RFC.`6455`.Violation) -> sending IETF.RFC.`6455`.Event?? { nil }
}
