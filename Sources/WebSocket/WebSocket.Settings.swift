public import Cardinal
import Product_Macro

extension WebSocket {
    @Memberwise
    public struct Settings: Hashable, Sendable {
        public var frame: Cardinal = 1_048_576

        public var message: Cardinal = 1_048_576

        public var fragment: Cardinal = 65_536

        public var heartbeat: Heartbeat? = .standard

        public var farewell: Duration = .seconds(5)
    }
}
