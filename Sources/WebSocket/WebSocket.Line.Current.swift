extension WebSocket.Line {
    enum Current {
        case part
        case last(ticket: Int)
        case farewell
    }
}
