extension WebSocket {
    public struct Heartbeat: Hashable, Sendable {
        public let interval: Duration

        public let patience: Duration

        public init(interval: Duration, patience: Duration) {
            self.interval = interval
            self.patience = patience
        }
    }
}

extension WebSocket.Heartbeat {
    public static let standard = Self(interval: .seconds(30), patience: .seconds(10))
}
