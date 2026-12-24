public import Cardinal

extension WebSocket {
    public struct Settings: Hashable, Sendable {
        public var frame: Cardinal

        public var message: Cardinal

        public var fragment: Cardinal

        public var heartbeat: Heartbeat?

        public var farewell: Duration

        public init(
            frame: Cardinal = 1_048_576,
            message: Cardinal = 1_048_576,
            fragment: Cardinal = 65_536,
            heartbeat: Heartbeat? = .standard,
            farewell: Duration = .seconds(5)
        ) {
            self.frame = frame
            self.message = message
            self.fragment = fragment
            self.heartbeat = heartbeat
            self.farewell = farewell
        }
    }
}
