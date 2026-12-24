import IETF_RFC_6455

extension WebSocket.Line {
    enum Parcel {
        case message(IETF.RFC.`6455`.Message, ticket: Int)
        case close(IETF.RFC.`6455`.Close)
    }
}

extension WebSocket.Line.Parcel {
    func has(ticket: Int) -> Bool {
        if case .message(_, ticket) = self { true } else { false }
    }
}
